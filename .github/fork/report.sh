#!/usr/bin/env bash
# Opens, updates and closes the issues of .github/workflows/fork-build.yml.
# Usage: report.sh failure|success|plan-ended
set -euo pipefail

readonly FAILURE_LABEL=fork-build
readonly PLAN_LABEL=fork-plan-end

open_issue() {
	gh issue list --repo "$GITHUB_REPOSITORY" --state open --label "$1" --json number --jq '.[0].number // ""'
}

case "$1" in
failure)
	reason="The run failed before it named a reason; its log shows the failing job and step."
	if [ -s "${REASON_FILE:-}" ]; then
		reason=$(cat "$REASON_FILE")
	fi
	issue=$(open_issue "$FAILURE_LABEL")
	if [ -z "$issue" ]; then
		gh issue create --repo "$GITHUB_REPOSITORY" --label "$FAILURE_LABEL" \
			--title "The fork build can't follow upstream" \
			--body "**Problem.** The fork build stopped, so \`@davidvornholt/lib-fints\` doesn't get upstream's latest release or the latest changes of the transfer pull request (\`robocode13/lib-fints#50\`), and Kontor stays on the last published version.

**Outcome.** The fork build publishes again or finds the published package current, and the run that does closes this issue.

## Evidence

$reason

Run: $RUN_URL

FORK.md says how to repair the build."
	elif [ "$(gh issue view "$issue" --repo "$GITHUB_REPOSITORY" --json body,comments |
		jq --arg reason "$reason" '[.body, .comments[].body] | any(contains($reason))')" != true ]; then
		gh issue comment "$issue" --repo "$GITHUB_REPOSITORY" --body "The build now fails for another reason:

$reason

Run: $RUN_URL"
	fi
	;;
success)
	issue=$(open_issue "$FAILURE_LABEL")
	if [ -n "$issue" ]; then
		gh issue close "$issue" --repo "$GITHUB_REPOSITORY" \
			--comment "The fork build ran through in $RUN_URL${PUBLISHED:+ and published $PUBLISHED}."
	fi
	;;
plan-ended)
	if [ -z "$(open_issue "$PLAN_LABEL")" ]; then
		gh issue create --repo "$GITHUB_REPOSITORY" --label "$PLAN_LABEL" \
			--title "Upstream released SEPA transfers: move Kontor back to lib-fints and stop the fork build" \
			--body "**Problem.** Upstream's latest release contains \`robocode13/lib-fints#$PLAN_ENDED\`, so SEPA transfers are in the upstream package, and the fork build has no reason to go on.

**Outcome.** Kontor depends on upstream's lib-fints again, and the fork build is stopped, as FORK.md's section on the end of the plan describes."
	fi
	;;
*)
	echo "unknown report: $1" >&2
	exit 1
	;;
esac
