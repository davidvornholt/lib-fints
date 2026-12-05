#!/usr/bin/env bash
# Writes plan-ended=<pull request> to $GITHUB_OUTPUT once upstream's latest
# release contains one of the upstream pull requests that add SEPA transfers,
# which ends the fork's plan (FORK.md), and plan-ended= before that.
set -euo pipefail

readonly UPSTREAM_REPO=robocode13/lib-fints
# #50 is David's, #51 a competing one
readonly TRANSFER_PRS=(50 51)

git remote add upstream "https://github.com/$UPSTREAM_REPO.git" 2>/dev/null || true
git fetch --quiet --tags upstream
release_tag="v$(npm view lib-fints version)"

plan_ended=
for pr in "${TRANSFER_PRS[@]}"; do
	merge_commit=$(gh pr view "$pr" --repo "$UPSTREAM_REPO" --json state,mergeCommit \
		--jq 'select(.state == "MERGED") | .mergeCommit.oid')
	if [ -n "$merge_commit" ] && git merge-base --is-ancestor "$merge_commit" "$release_tag" 2>/dev/null; then
		plan_ended=$pr
	fi
done
echo "plan-ended=$plan_ended" >>"$GITHUB_OUTPUT"
