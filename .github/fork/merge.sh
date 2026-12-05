#!/usr/bin/env bash
# Merges upstream's latest release and #50's branch into the checkout of dv,
# and refuses merges that change what runs with the fork's credentials. Sourced
# by prepare.sh, which tests the result, and by push-merges.sh, which repeats
# the merges in the release job from trusted refs alone and pushes them.
# Sets start (dv before the merges) and merged (what was merged).
# On failure, the reason goes to $REASON_FILE for the issue the workflow opens.

readonly UPSTREAM_REPO=robocode13/lib-fints
readonly UPSTREAM_PACKAGE=lib-fints
readonly TRANSFER_BRANCH=feat/sepa-credit-transfer
# Paths a merge from upstream may not change on its own, because they decide
# what runs with the fork's credentials
readonly GUARDED=(.github/workflows .github/actions .github/fork)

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

merge_upstream() {
	git config user.name 'github-actions[bot]'
	git config user.email '41898282+github-actions[bot]@users.noreply.github.com'

	git remote add upstream "https://github.com/$UPSTREAM_REPO.git" 2>/dev/null || true
	git fetch --quiet --tags upstream
	git fetch --quiet origin dv

	if [ "$(git rev-parse HEAD)" != "$(git rev-parse origin/dv)" ]; then
		fail "The checkout is not dv's tip."
	fi
	start=$(git rev-parse HEAD)

	release=$(npm view "$UPSTREAM_PACKAGE" version)
	release_tag="v$release"
	if ! git rev-parse --quiet --verify "refs/tags/$release_tag^{commit}" >/dev/null; then
		fail "Upstream published $UPSTREAM_PACKAGE $release on npm, but its repository has no tag $release_tag to build it from."
	fi

	merged=()
	merge_into_dv "$release_tag" "upstream release $release_tag"
	if git fetch --quiet origin "$TRANSFER_BRANCH"; then
		merge_into_dv FETCH_HEAD "$TRANSFER_BRANCH (upstream pull request 50)"
	elif [ -z "$PLAN_ENDED" ]; then
		fail "The branch $TRANSFER_BRANCH of upstream pull request 50 is gone, but no upstream release contains SEPA transfers yet. Decide with David how the fork goes on; FORK.md describes the plan."
	fi

	guarded=$(git diff --name-only "$start" HEAD -- "${GUARDED[@]}")
	if [ -n "$guarded" ]; then
		# shellcheck disable=SC2016 # The backticks are Markdown for the issue, not command substitution.
		fail "Merging ${merged[*]} changes $(sed 's/^/`/; s/$/`/' <<<"$guarded" | paste -sd, - | sed 's/,/, /g'), which decide what runs with the fork's credentials, so the build doesn't push it on its own. Review the change and merge it by hand as FORK.md describes."
	fi
}
