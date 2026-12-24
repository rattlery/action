#!/usr/bin/env bash
set -euo pipefail

report=$RUNNER_TEMP/contracts.md
# A fork's token cannot write, the job summary has the report.
if [ ! -s "$report" ] || [ "$HEAD_REPO" != "$REPO" ]; then
  exit 0
fi

marker="<!-- rattlery-contracts ${PACKAGE_PATH//[^A-Za-z0-9._\/-]/} -->"
# GitHub refuses a comment over 65536 characters.
body=$(jq -Rs --arg marker "$marker" '
  if length > 65000
  then .[:65000] + "\n</pre>\n\nCut short, the job summary has it all.\n"
  else . end
  | {body: ($marker + "\n" + .)}' "$report")

post() {
  local id
  id=$(gh api --paginate "repos/$REPO/issues/$PR/comments" |
    jq -r --arg marker "$marker" '.[]
      | select(.user.login == "github-actions[bot]" and (.body | startswith($marker))) | .id' |
    tr -d '\r' | head -n 1) || return
  if [ -n "$id" ]; then
    gh api -X PATCH "repos/$REPO/issues/comments/$id" --input - --silent <<<"$body"
  else
    gh api "repos/$REPO/issues/$PR/comments" --input - --silent <<<"$body"
  fi
}

post || echo "::notice::No pull request comment: give the job pull-requests: write. The job summary has the report."
