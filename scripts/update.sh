#!/usr/bin/env bash
set -euo pipefail
here=$(dirname "${BASH_SOURCE[0]}")
. "$here/diff.sh"
work=$RUNNER_TEMP/update
body=$work/body.md
pkg=$(cd "${PACKAGE_PATH:-.}" && pwd)
slug=$(git -C "$pkg" rev-parse --show-prefix)
slug=${slug%/}
slug=${slug//[^A-Za-z0-9_-]/-}
branch=rtly/update${slug:+-$slug}
title="Update Rattle packages${slug:+ in $slug}"
bot="41898282+github-actions[bot]@users.noreply.github.com"

versions() {
  local before=$1 after=$2 name old new
  while read -r name new; do
    old=$(awk -v n="$name" '$1 == n { print $2 }' <<<"$before")
    if [ "$old" != "$new" ] && safe "$name" "${old:-0}" "$new"; then
      echo "$name ${old:--} $new"
    fi
  done <<<"$after"
  while read -r name old; do
    new=$(awk -v n="$name" '$1 == n { print $2 }' <<<"$after")
    if [ -z "$new" ] && safe "$name" "$old" 0; then
      echo "$name $old -"
    fi
  done <<<"$before"
}

contracts() {
  local name old new out changes
  while read -r name old new; do
    [ -n "$name" ] && [ "$old" != - ] && [ "$new" != - ] || continue
    if out=$(cd "$pkg" && rtly diff "$name" "$old" "$new" --json) &&
      changes=$(render --argjson new false <<<"$out"); then
      [ -z "$changes" ] || printf '%s %s to %s\n%s\n' "$name" "$old" "$new" "$changes"
    else
      printf '%s %s to %s: could not be compared\n' "$name" "$old" "$new"
    fi
  done <<<"$1"
}

prove() {
  mkdir -p "$work/run"
  RUNNER_TEMP="$work/run" PACKAGE_PATH="$pkg" GITHUB_OUTPUT=/dev/null GITHUB_STEP_SUMMARY=/dev/null \
    MIN_PROVED=0 bash "$here/prove.sh" >&2
}

proofs() {
  jq -r '(.properties | length) as $total
    | ([.properties[] | select(.status == "proved")] | length) as $proved
    | if $total == 0 then "The build passed. This project claims no properties of its own."
      else "The build passed: \($proved) of \($total) properties proved." end,
      (.properties[] | select(.status != "proved") | "- <code>\(.name | @html)</code> (\(.status | @html))"),
      (.unproved_modules[]? | "- unproved module <code>\(@html)</code>")' "$work/run/claims.json" | tr -d '\r'
}

update() {
  local before after list changes failed='' name old new
  rm -rf "$work"
  mkdir -p "$work"
  before=$(locked "$pkg")
  (cd "$pkg" && rtly update --latest)
  git -C "$pkg" add -u :/
  if git -C "$pkg" diff --cached --quiet; then
    echo "Nothing to update."
    return
  fi
  after=$(locked "$pkg")
  # Committed before the proof check, so nothing the new packages run can add to it.
  git -C "$pkg" -c user.name="github-actions[bot]" -c user.email="$bot" \
    commit -q -m "chore(deps): update Rattle packages"
  git -C "$pkg" rev-parse HEAD >"$work/commit"
  list=$(versions "$before" "$after")
  changes=$(contracts "$list")
  prove || failed=1
  {
    if [ -n "$failed" ]; then
      printf '> [!WARNING]\n> **The proof check failed with these versions.** See the [run log](%s).\n\n' "$RUN_URL"
    fi
    printf '## Packages\n\n'
    while read -r name old new; do
      if [ -z "$name" ]; then
        echo "No locked version changed."
      elif [ "$old" = - ]; then
        echo "- \`$name\` added at $new"
      elif [ "$new" = - ]; then
        echo "- \`$name\` $old removed"
      else
        echo "- \`$name\` $old to $new"
      fi
    done <<<"$list"
    printf '\n## Contract changes\n\n'
    if [ -n "$changes" ]; then
      printf '<pre>\n%s\n</pre>\n' "$changes"
    else
      echo "None found in the updated packages."
    fi
    printf '\n## Proof check\n\n'
    if [ -n "$failed" ]; then
      echo "Failed on the runner. The [run log]($RUN_URL) says where."
    else
      proofs
    fi
    printf '\n---\n\nOpened by the [update workflow](%s). Nothing merges it for you. ' "$RUN_URL"
    echo "Your other workflows do not start on it: close and reopen it to run them."
  } >"$work/report.md"
  mv "$work/report.md" "$body"
  cat "$body" >>"$GITHUB_STEP_SUMMARY"
}

remote() {
  git -C "$pkg" -c credential.helper= -c credential.helper='!gh auth git-credential' "$@"
}

refused() {
  echo "::error::$1"
  printf '## Pull request not opened\n\n%s\n' "$1" >>"$GITHUB_STEP_SUMMARY"
  exit 1
}

publish() {
  local head number json out
  [ -s "$body" ] || return 0
  head=$(remote ls-remote origin "refs/heads/$branch" | cut -f1)
  if [ -n "$head" ]; then
    remote fetch -q --depth=1 origin "$head"
    if [ "$(git -C "$pkg" log -1 --format=%ae "$head")" != "$bot" ]; then
      echo "::warning::$branch has a commit from someone else, so it was left as it is. Merge or delete it to get new updates."
      return
    fi
  fi
  remote push -q --force-with-lease="refs/heads/$branch:$head" origin "$(<"$work/commit"):refs/heads/$branch" ||
    refused "Could not push $branch: give the job contents: write."
  number=$(gh api "repos/$REPO/pulls?state=open&head=${REPO%%/*}:$branch" | jq -r '.[0].number // empty' | tr -d '\r')
  # GitHub refuses a body over 65536 characters.
  json=$(jq -Rs --arg title "$title" '
    if length > 65000 then .[:65000] + "\n\nCut short, the job summary has it all.\n" else . end
    | {title: $title, body: .}' "$body")
  if [ -n "$number" ]; then
    gh api -X PATCH "repos/$REPO/pulls/$number" --input - --silent <<<"$json"
    return
  fi
  json=$(jq --arg head "$branch" --arg base "$BASE_BRANCH" '. + {head: $head, base: $base}' <<<"$json")
  if ! out=$(gh api "repos/$REPO/pulls" --input - --silent <<<"$json" 2>&1); then
    echo "$out"
    if [[ $out == *"not permitted to create"* ]]; then
      refused "GitHub refused the pull request. In Settings, Actions, General, turn on 'Allow GitHub Actions to create and approve pull requests', then run the workflow again. An organisation may have to allow it first."
    fi
    refused "Could not open the pull request: give the job pull-requests: write, and see the log of this step."
  fi
}

case ${1:-} in
  update) update ;;
  publish) publish ;;
  *)
    echo "usage: update.sh update|publish" >&2
    exit 2
    ;;
esac
