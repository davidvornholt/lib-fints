#!/usr/bin/env bash
# Repeats the prepare job's merges into dv and pushes them, in the release job.
# It trusts nothing the prepare job left except the tree it tested
# ($EXPECTED_TREE): it merges the same refs itself, with this script from dv as
# it was before the merges, and pushes only when the result is that tree.
set -euo pipefail

: "${REASON_FILE:?}" "${EXPECTED_TREE:?}" "${PLAN_ENDED?}"

# shellcheck source=.github/fork/merge.sh
. "$(dirname "$0")/merge.sh"

merge_upstream
if [ "${#merged[@]}" -eq 0 ]; then
	fail "The release job found nothing to merge, although the prepare job merged something. dv probably took the merges meanwhile; the next run checks again."
fi
if [ "$(git rev-parse 'HEAD^{tree}')" != "$EXPECTED_TREE" ]; then
	fail "The release job's merges of ${merged[*]} differ from the ones the prepare job tested, so it doesn't push them. Upstream or the transfer branch probably moved meanwhile; the next run checks again."
fi
# Not forced: when dv moved on meanwhile, the push fails and the next run merges again
git push --quiet origin HEAD:refs/heads/dv
echo "Pushed the merges of ${merged[*]} to dv. The run that push starts publishes them."
