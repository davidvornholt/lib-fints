#!/usr/bin/env bash
# Keeps the dv branch on upstream's latest release and on #50's branch, tests it,
# and publishes @davidvornholt/lib-fints when the package content changed.
# FORK.md explains the plan. Runs in .github/workflows/fork-build.yml.
#
# Merges are tested and pushed to dv; publishing happens only in a run whose
# triggering commit is dv's tip, so the npm provenance names the commit that was
# built. A push to dv starts that run.
#
# On failure, the reason goes to $REASON_FILE for the issue the workflow opens.
set -euo pipefail

readonly UPSTREAM_REPO=robocode13/lib-fints
readonly UPSTREAM_PACKAGE=lib-fints
readonly PACKAGE=@davidvornholt/lib-fints
readonly TRANSFER_BRANCH=feat/sepa-credit-transfer
# Upstream pull requests that add SEPA transfers: #50 is David's, #51 a competing one.
readonly TRANSFER_PRS=(50 51)
# Files whose change changes the published package
readonly PACKAGE_INPUTS=(src package.json tsconfig.json LICENSE)

: "${REASON_FILE:?}" "${GITHUB_OUTPUT:?}" "${GITHUB_SHA:?}"

fail() {
	printf '%s\n' "$*" >"$REASON_FILE"
	echo "::error::$*"
	exit 1
}

# Merges a ref into HEAD unless HEAD already contains it.
merge_into_dv() {
	local ref=$1 label=$2
	if git merge-base --is-ancestor "$ref" HEAD; then
		echo "dv already contains $label."
		return
	fi
	if ! git merge --no-ff --no-edit -m "Merge $label into dv" "$ref"; then
		local files
		# shellcheck disable=SC2016 # The backticks are Markdown for the issue, not command substitution.
		files=$(git diff --name-only --diff-filter=U | sed 's/^/`/; s/$/`/' | paste -sd, - | sed 's/,/, /g')
		git merge --abort
		fail "Merging $label into dv conflicts in ${files:-files git did not list}. Merge it by hand as FORK.md describes."
	fi
	merged+=("$label")
}

git config user.name 'github-actions[bot]'
git config user.email '41898282+github-actions[bot]@users.noreply.github.com'

git remote add upstream "https://github.com/$UPSTREAM_REPO.git" 2>/dev/null || true
git fetch --quiet --tags upstream main
git fetch --quiet origin main dv

# The fork's main only mirrors upstream's main.
if [ "$(git rev-parse origin/main)" != "$(git rev-parse upstream/main)" ]; then
	if ! git merge-base --is-ancestor origin/main upstream/main; then
		fail "The fork's main has commits that upstream's main lacks, so it can't follow upstream. main only mirrors upstream: move those commits to a branch, then reset main to upstream's."
	fi
	git push --quiet origin upstream/main:refs/heads/main
	echo "Moved the fork's main to upstream's $(git rev-parse --short upstream/main)."
fi

release=$(npm view "$UPSTREAM_PACKAGE" version)
release_tag="v$release"
if ! git rev-parse --quiet --verify "refs/tags/$release_tag^{commit}" >/dev/null; then
	fail "Upstream published $UPSTREAM_PACKAGE $release on npm, but its repository has no tag $release_tag to build it from."
fi

# The plan ends once an upstream release contains SEPA transfers.
plan_ended=
for pr in "${TRANSFER_PRS[@]}"; do
	merge_commit=$(gh pr view "$pr" --repo "$UPSTREAM_REPO" --json state,mergeCommit \
		--jq 'select(.state == "MERGED") | .mergeCommit.oid')
	if [ -n "$merge_commit" ] && git merge-base --is-ancestor "$merge_commit" "$release_tag" 2>/dev/null; then
		plan_ended=$pr
	fi
done
echo "plan-ended=$plan_ended" >>"$GITHUB_OUTPUT"

if [ "$(git rev-parse HEAD)" != "$(git rev-parse origin/dv)" ]; then
	fail "The checkout is not dv's tip."
fi

merged=()
merge_into_dv "$release_tag" "upstream release $release_tag"
if git fetch --quiet origin "$TRANSFER_BRANCH"; then
	merge_into_dv FETCH_HEAD "$TRANSFER_BRANCH (upstream pull request 50)"
elif [ -z "$plan_ended" ]; then
	fail "The branch $TRANSFER_BRANCH of upstream pull request 50 is gone, but no upstream release contains SEPA transfers yet. Decide with David how the fork goes on; FORK.md describes the plan."
fi

log=$(mktemp)
if ! { pnpm install --frozen-lockfile && pnpm run build && pnpm run test -- --run; } >"$log" 2>&1; then
	cat "$log"
	failures=$(grep -E '^ *(FAIL|×)|error TS|^ *✖|ERR_PNPM' "$log" | head -n 30 || true)
	what=${merged[*]:+after merging ${merged[*]}}
	fail "Install, build or tests fail on dv ${what:-at $(git rev-parse --short HEAD)}:
\`\`\`
${failures:-(no failing test named; see the run log)}
\`\`\`"
fi
cat "$log"

if [ "${#merged[@]}" -gt 0 ]; then
	git push --quiet origin HEAD:refs/heads/dv
	echo "Pushed the merges of ${merged[*]} to dv. The run that push starts publishes them."
	exit 0
fi

# Publishing attests GITHUB_SHA, so only a run triggered at dv's tip publishes.
if [ "$(git rev-parse HEAD)" != "$GITHUB_SHA" ]; then
	echo "dv moved on since this run started; the run for its tip publishes."
	exit 0
fi

base=$(node -p 'require("./package.json").version')
if ! versions=$(git tag --list 'dv-*' | node .github/fork/versions.cjs "$base" 2>&1); then
	fail "Can't number the next build of upstream $base: $versions"
fi
read -r last_tag version <<<"$versions"
if [ "$last_tag" != - ] && git diff --quiet "$last_tag" HEAD -- "${PACKAGE_INPUTS[@]}"; then
	echo "The package content is the same as in $last_tag; nothing to publish."
	exit 0
fi

if npm view "$PACKAGE@$version" version >/dev/null 2>&1; then
	echo "$PACKAGE@$version is on npm already, from a run that failed before tagging it."
else
	# The published package names the fork and ships its source, which LGPL-2.1 asks of
	# a modified version. The manifest stays upstream's in git, so upstream's version
	# bumps merge without conflicts.
	node .github/fork/package-manifest.cjs "$PACKAGE" "$version"
	pack_dir=$(mktemp -d)
	npm pack --ignore-scripts --pack-destination "$pack_dir" >/dev/null
	tar -tzf "$pack_dir"/*.tgz
	npm publish "$pack_dir"/*.tgz --ignore-scripts --provenance --access public --tag latest
	git checkout -- package.json README.md
fi

git tag "dv-$version" HEAD
git push --quiet origin "refs/tags/dv-$version"
echo "published=$version" >>"$GITHUB_OUTPUT"
echo "Published $PACKAGE@$version."
