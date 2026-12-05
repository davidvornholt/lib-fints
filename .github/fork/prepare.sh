#!/usr/bin/env bash
# Brings dv up to upstream's latest release and #50's branch, tests it and packs
# @davidvornholt/lib-fints when the package changed. FORK.md explains the plan.
# Runs in the prepare job of .github/workflows/fork-build.yml, which has no
# credentials: this script runs code from upstream, and the release job pushes
# and publishes what it leaves in $OUT_DIR.
#
# Writes state=<state> to $GITHUB_OUTPUT:
#   merged   dv takes new merges, which passed the tests; the release job
#            repeats them and pushes them, and the run that push starts publishes
#   publish  package.tgz is the next version of the package, built at dv's tip
#   stale    dv moved on since the run started; the run for its tip carries on
#   current  the published package is dv's tip already
# On failure, the reason goes to $REASON_FILE for the issue the workflow opens.
set -euo pipefail

readonly PACKAGE=@davidvornholt/lib-fints
# Paths whose change changes the published package
readonly PACKAGE_INPUTS=(src package.json pnpm-lock.yaml pnpm-workspace.yaml tsconfig.json biome.json LICENSE README.md FORK.md .github/fork/package-manifest.cjs)

: "${REASON_FILE:?}" "${GITHUB_OUTPUT:?}" "${GITHUB_SHA:?}" "${OUT_DIR:?}" "${PLAN_ENDED?}"

# shellcheck source=.github/fork/merge.sh
. "$(dirname "$0")/merge.sh"

output() {
	echo "$1" >>"$GITHUB_OUTPUT"
}

# Prints the npm metadata field $2 of $1, or nothing when npm doesn't know the package.
npm_view() {
	local out
	if ! out=$(npm view "$1" "$2" --json 2>&1); then
		if grep -q E404 <<<"$out"; then
			return
		fi
		fail "npm can't tell what $1 has: $out"
	fi
	printf '%s\n' "$out"
}

merge_upstream
# Taken before any of upstream's code runs; the release job pushes only its own
# merges, and only when they come to this tree
output "tree=$(git rev-parse 'HEAD^{tree}')"

log=$(mktemp)
if ! { pnpm install --frozen-lockfile && pnpm run build && pnpm run test -- --run && node --test .github/fork/test-*.cjs; } >"$log" 2>&1; then
	cat "$log"
	failures=$(grep -E '×|FAIL|error TS|ERR_PNPM|not ok' "$log" | head -n 30 || true)
	what=${merged[*]:+after merging ${merged[*]}}
	fail "Install, build or tests fail on dv ${what:-at $(git rev-parse --short HEAD)}:
\`\`\`
${failures:-(no failing test named; see the run log)}
\`\`\`"
fi
cat "$log"

if [ "${#merged[@]}" -gt 0 ]; then
	output state=merged
	echo "Merged ${merged[*]}. The release job repeats the merges and pushes them to dv, and the run that push starts publishes them."
	exit 0
fi

# npm provenance names the commit that triggered the run, so only a run triggered
# at dv's tip publishes.
if [ "$(git rev-parse HEAD)" != "$GITHUB_SHA" ]; then
	output state=stale
	echo "dv moved on since this run started; the run for its tip publishes."
	exit 0
fi

# npm, not git, records what was published: each version names its commit in gitHead.
published_head=$(npm_view "$PACKAGE" gitHead | jq -r '. // ""')
published_versions=$(npm_view "$PACKAGE" versions)
if [ -n "$published_versions" ] && [ -z "$published_head" ]; then
	fail "The latest version of $PACKAGE names no commit in gitHead, so the build can't tell whether dv changed since. Check the package on npm."
fi
if [ -n "$published_head" ] && git cat-file -e "$published_head^{commit}" 2>/dev/null &&
	git diff --quiet "$published_head" HEAD -- "${PACKAGE_INPUTS[@]}"; then
	output state=current
	echo "The published package is built from $published_head, whose package content dv still has."
	exit 0
fi

base=$(node -p 'require("./package.json").version')
if ! version=$(node .github/fork/versions.cjs "$base" <<<"${published_versions:-[]}" 2>&1); then
	fail "Can't number the next build of upstream $base: $version"
fi

# The published package names the fork, marks the files it changed and ships its
# source, which LGPL-2.1 asks of a modified version. git keeps upstream's manifest,
# so that upstream's version bumps merge without conflicts.
node .github/fork/package-manifest.cjs "$PACKAGE" "$version" "$release_tag"
pnpm run build >"$log" 2>&1 || {
	cat "$log"
	fail "The build fails once the published copy marks the files the fork changed; see the run log."
}
npm pack --ignore-scripts --pack-destination "$OUT_DIR" >/dev/null
mv "$OUT_DIR"/*.tgz "$OUT_DIR/package.tgz"
tar -tzf "$OUT_DIR/package.tgz"

# Anyone with the package can rebuild it from its source, as the LGPL asks. npm
# never packs a lockfile, so the rebuild resolves the declared version ranges.
rebuild=$(mktemp -d)
tar -xzf "$OUT_DIR/package.tgz" -C "$rebuild"
if ! (cd "$rebuild/package" && rm -rf dist && pnpm install --no-frozen-lockfile --ignore-scripts &&
	pnpm run build && test -f dist/index.js && test -f dist/types/index.d.ts) >"$log" 2>&1; then
	cat "$log"
	fail "The packed package can't be rebuilt from its own source; see the run log."
fi

git checkout -- .
output "version=$version"
output state=publish
echo "Packed $PACKAGE@$version."
