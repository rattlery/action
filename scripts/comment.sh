#!/usr/bin/env bash
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/package.sh"

report=$RUNNER_TEMP/contracts.md
marker="<!-- rattlery-contracts $id -->"
body="" notice="The old pull request comment could not be updated and may be out of date."
if [ -s "$report" ]; then
  # GitHub refuses a comment over 65536 characters.
  body=$(jq -Rs --arg marker "$marker" '
    if length > 65000
    then .[:65000] + "\n</pre>\n\nCut short, the job summary has it all.\n"
    else . end
    | {body: ($marker + "\n" + .)}' "$report")
  notice="The pull request comment was not written: give the job pull-requests: write. An older comment may be out of date. The job summary has the report."
fi
# A later use of the action in this job must not post this report again.
rm -f "$report"
# A fork's token cannot write, the job summary has the report.
if [ "$HEAD_REPO" != "$REPO" ]; then
  exit 0
fi

post() {
  local id
  id=$(gh api --paginate "repos/$REPO/issues/$PR/comments" |
    jq -r --arg marker "$marker" '.[]
      | select(.user.login == "github-actions[bot]" and (.body | startswith($marker))) | .id' |
    tr -d '\r' | head -n 1) || return
  # Without a report, only an old comment is wrong. No new one is made.
  if [ -z "$body" ]; then
    [ -n "$id" ] || return 0
    body=$(jq -n --arg body "$marker"$'\n'"The contracts of $title at $commit could not be compared: $RUN_URL" \
      '{body: $body}') || return
  fi
  if [ -n "$id" ]; then
    gh api -X PATCH "repos/$REPO/issues/comments/$id" --input - --silent <<<"$body"
  else
    gh api "repos/$REPO/issues/$PR/comments" --input - --silent <<<"$body"
  fi
}

post || echo "::notice::$notice"
