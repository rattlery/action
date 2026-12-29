#!/usr/bin/env bash
set -euo pipefail
here=$(dirname "${BASH_SOURCE[0]}")
. "$here/diff.sh"
work=$RUNNER_TEMP/update
pkg=$(cd "${PACKAGE_PATH:-.}" && pwd)
prefix=$(git -C "$pkg" rev-parse --show-prefix)
slug=${prefix%/}
slug=${slug//[^A-Za-z0-9_-]/-}
branch=rtly/update${slug:+-$slug}
subject="chore(deps): update Rattle packages"
bot="41898282+github-actions[bot]@users.noreply.github.com"
# The only files of a project that an update may write.
files=(rtly.lock rtly.toml MODULE.bazel rattlery.json .bazelrc .bazelignore)

# A version, or - for a package that was added or removed.
listed() {
  [[ $2 == - && $3 == - ]] && return 1
  safe "$1" "${2/#-/0}" "${3/#-/0}"
}

versions() {
  local before=$1 after=$2 name old new
  while read -r name new; do
    old=$(awk -v n="$name" '$1 == n { print $2 }' <<<"$before")
    if [ "$old" != "$new" ] && listed "$name" "${old:--}" "$new"; then
      echo "$name ${old:--} $new"
    fi
  done <<<"$after"
  while read -r name old; do
    new=$(awk -v n="$name" '$1 == n { print $2 }' <<<"$after")
    if [ -z "$new" ] && listed "$name" "$old" -; then
      echo "$name $old -"
    fi
  done <<<"$before"
}

contracts() {
  local name old new out changes word
  while read -r name old new; do
    [ "$old" != - ] && [ "$new" != - ] || continue
    word=unknown
    if out=$(cd "$pkg" && rtly diff "$name" "$old" "$new" --json) &&
      changes=$(render --argjson new false --argjson raw true <<<"$out") &&
      word=$(overall <<<"$out"); then
      [ -z "$changes" ] || printf '%s %s to %s\n%s\n' "$name" "$old" "$new" "$changes"
    else
      printf '%s %s to %s: could not be compared\n' "$name" "$old" "$new"
    fi
    echo "$name $word" >>"$work/out/verdicts"
  done <<<"$1"
}

change() {
  local before after list name
  rm -rf "$work"
  if [ ! -f "$pkg/rtly.lock" ]; then
    echo "::warning::No rtly.lock in ${PACKAGE_PATH:-.}: set path to the folder that holds it."
    return
  fi
  before=$(locked "$pkg")
  (cd "$pkg" && rtly update --latest)
  after=$(locked "$pkg")
  list=$(versions "$before" "$after")
  if [ -z "$list" ]; then
    echo "No version changed: nothing to do."
    return
  fi
  mkdir -p "$work/out/files"
  echo "$list" >"$work/out/packages"
  contracts "$list" >"$work/out/contracts"
  truncate -s '<200000' "$work/out/contracts"
  for name in "${files[@]}"; do
    if [ -f "$pkg/$name" ] && [ ! -L "$pkg/$name" ] &&
      [ -n "$(git -C "$pkg" status --porcelain --untracked-files=all -- "$name")" ]; then
      cp "$pkg/$name" "$work/out/files/$name"
    fi
  done
  {
    echo "changed=true"
    echo "name=rtly-update${slug:+-$slug}"
  } >>"$GITHUB_OUTPUT"
}

# What ended a run for want of room or network, which says nothing about the proofs.
cut_off() {
  local free
  free=$(df -Pk "$HOME" | awk 'NR == 2 { print $4 }')
  if [ "${free:-0}" -lt $((1024 * 1024)) ] || grep -qE 'No space left on device|Disk quota exceeded' "$1"; then
    echo disk
  elif grep -qE 'OutOfMemoryError|Cannot allocate memory|Server terminated abruptly|\((Killed|Exit 137)\)' "$1"; then
    echo memory
  elif grep -qE 'Error downloading|UnknownHostException|Unknown host|Could not resolve host|Temporary failure in name resolution|Network is unreachable|Connection (reset|refused|timed out)|(connect|Read) timed out|GET returned 5[0-9][0-9]' "$1"; then
    echo network
  fi
}

check() {
  local outcome=failed why='' claims=$work/run/claims.json log=$work/proof.log
  mkdir -p "$work/run"
  # This job never saves the cache, so a new one only stores every build output a second time.
  [ -n "$(ls -A "$HOME/.cache/rtly-bazel/disk" 2>/dev/null)" ] || export CACHE=false
  # Before the log is captured: a job that GitHub cuts off never prints it.
  bash "$here/memory.sh"
  df -h "$HOME"
  if RUNNER_TEMP="$work/run" PACKAGE_PATH="$pkg" GITHUB_OUTPUT=/dev/null GITHUB_STEP_SUMMARY=/dev/null \
    MIN_PROVED=0 bash "$here/prove.sh" >"$log" 2>&1; then
    outcome=built
  elif grep -qE 'no rattle_library( to claim|$)' "$log"; then
    outcome=nolibrary
  fi
  cat "$log"
  df -h "$HOME"
  [ "$outcome" != failed ] || why=$(cut_off "$log")
  [ -z "$why" ] || outcome=unfinished
  if [ "$outcome" = built ]; then
    jq -c '{outcome: "built", total: (.properties | length),
      proved: ([.properties[] | select(.status == "proved")] | length),
      unproved: ([(.properties[] | select(.status != "proved") | "\(.name) (\(.status))"),
        (.unproved_modules[]? | "unproved module \(.)")] | .[:50] | map(.[:200]))}' "$claims"
  else
    jq -nc --arg outcome "$outcome" --arg why "$why" '{outcome: $outcome, why: $why} | del(.why | select(. == ""))'
  fi | tr -d '\r' | sed 's/^/verdict=/' >>"$GITHUB_OUTPUT"
}

refused() {
  echo "::error::$1"
  printf '## Pull request not opened\n\n%s\n' "$1" >>"$GITHUB_STEP_SUMMARY"
  exit 1
}

# The artifact comes from a job that runs other people's code: take only what an update may write.
accept() {
  local in=$1 path name
  [ -s "$in/packages" ] || refused "The update holds no package list."
  while IFS= read -r -d '' path; do
    name=${path#"$in"/}
    case $name in
      packages | contracts | verdicts) ;;
      files/*) [[ " ${files[*]} " == *" ${name#files/} "* ]] || refused "The update holds a file it may not write." ;;
      *) refused "The update holds a file it may not write." ;;
    esac
    [ -f "$path" ] && [ ! -L "$path" ] || refused "The update holds something that is not a plain file."
    [ "$(wc -c <"$path")" -le 1048576 ] || refused "A file of the update is over 1 MiB."
  done < <(find "$in" -mindepth 1 ! -type d -print0)
}

# Everything goes inside <pre>, where GitHub reads no Markdown. Whole lines only, so a cut breaks nothing.
harmless() {
  tr -d '\000-\010\013-\037' |
    sed 's/&/\&amp;/g; s/#/\&#35;/g; s/</\&lt;/g; s/>/\&gt;/g; s/@/\&#64;/g
      s|://|\&#58;//|g; s/\([Gg][Hh]\)-\([0-9]\)/\1\&#45;\2/g' |
    LC_ALL=C awk -v max="$1" '{ used += length($0) + 1 }
      used <= max { print; next }
      !cut { print "Cut short."; cut = 1 }'
}

verdict() {
  local json=${VERDICT:-} outcome total proved why
  outcome=$(jq -r 'if (.outcome == "built" and (.total | type) == "number" and (.proved | type) == "number"
      and (.unproved | type) == "array") or .outcome == "failed" or .outcome == "nolibrary"
    then .outcome
    elif .outcome == "unfinished" and (.why == "disk" or .why == "memory" or .why == "network")
    then "\(.outcome) \(.why)" else "" end' <<<"$json" 2>/dev/null | tr -d '\r' || true)
  case $outcome in
    "unfinished "*)
      case ${outcome#* } in
        disk) why="the runner ran out of disk space" ;;
        memory) why="the runner ran out of memory" ;;
        network) why="a download failed" ;;
      esac
      printf '> [!WARNING]\n> **The proofs were not checked:** %s. This says nothing about the new versions. See the [run log](%s).\n' "$why" "$RUN_URL"
      ;;
    failed)
      printf '> [!WARNING]\n> **The proof check failed with these versions.** See the [run log](%s).\n' "$RUN_URL"
      ;;
    nolibrary)
      echo "**The proofs were not checked:** rtly found no rattle_library to claim here."
      ;;
    built)
      total=$(jq '.total | floor' <<<"$json" | tr -d '\r')
      proved=$(jq '.proved | floor' <<<"$json" | tr -d '\r')
      if [ "$total" = 0 ]; then
        echo "**The proofs were not checked:** rtly reported no claimed property here, so there was nothing to prove."
      elif [ "$total" = "$proved" ] && jq -e '.unproved == []' <<<"$json" >/dev/null; then
        echo "**The job that ran these packages reports $proved of $total properties proved.** Your own CI is the check."
      else
        echo "**The job that ran these packages reports a build, but not everything proved:** $proved of $total properties."
      fi
      if jq -e '.unproved != []' <<<"$json" >/dev/null; then
        printf '\n<pre>\n'
        jq -r '.unproved[:50][] | tostring | gsub("\n"; " ") | .[:200]' <<<"$json" | harmless 8000
        printf '</pre>\n'
      fi
      ;;
    *)
      echo "**The proofs were not checked:** the check did not finish. See the [run log]($RUN_URL)."
      ;;
  esac
}

# The verdict file is untrusted too: only these words are ever printed.
judged() {
  case $(awk -v n="$2" '$1 == n { print $2; exit }' "$1/verdicts" 2>/dev/null) in
    same) echo "None weaker" ;;
    stronger) echo "Stronger" ;;
    weaker) echo "**Weaker**" ;;
    check) echo "**Changed, please check**" ;;
    *) echo "Could not compare" ;;
  esac
}

report() {
  local in=$1 marker=$2 name old new row count=0 size=0
  printf '%s\n\n' "$marker"
  verdict
  printf '\n## Packages\n\n| Package | Old | New | Contracts | Compare |\n| --- | --- | --- | --- | --- |\n'
  while read -r name old new; do
    listed "$name" "$old" "$new" || continue
    if [ "$old" = - ]; then
      row="| \`$name\` | - | $new | Added | - |"
    elif [ "$new" = - ]; then
      row="| \`$name\` | $old | - | Removed | - |"
    else
      row="| \`$name\` | $old | $new | $(judged "$in" "$name") |"
      row+=" [compare](https://rattlery.dev/packages/$name/compare?from=${old//+/%2B}&to=${new//+/%2B}) |"
    fi
    count=$((count + 1))
    size=$((size + ${#row} + 1))
    # With the two <pre> blocks, this stays under GitHub's 65536 characters for a body.
    if [ "$count" -gt 100 ] || [ "$size" -gt 15000 ]; then
      printf '\nAnd more, see the changed files.\n'
      break
    fi
    echo "$row"
  done <"$in/packages"
  printf '\nThe Contracts column compares what the publisher claims in each version.\n'
  printf '\n## Contract changes, as the publisher claims them\n\n'
  if [ -s "$in/contracts" ]; then
    printf '<pre>\n'
    harmless 40000 <"$in/contracts"
    printf '</pre>\n'
  else
    echo "None found in the updated packages."
  fi
  printf '\n---\n\nOpened by the [update workflow](%s). Nothing merges it for you. ' "$RUN_URL"
  echo "Your pull request workflows wait until someone with write access selects Approve workflows to run."
}

remote() {
  git -C "$pkg" -c credential.helper= -c credential.helper='!gh auth git-credential' "$@"
}

pulls() {
  gh api --paginate "repos/$REPO/pulls?state=$1&head=${REPO%%/*}:$branch&per_page=100" | jq -s 'add // []'
}

# Plumbing only: no hook runs and no file of the checkout is touched.
commit() {
  local in=$1 top name blob
  top=$(git -C "$pkg" rev-parse --show-toplevel)
  for name in "${files[@]}"; do
    [ -f "$in/files/$name" ] || continue
    blob=$(git -C "$top" hash-object -w --path="$prefix$name" --stdin <"$in/files/$name")
    git -C "$top" update-index --add --cacheinfo "100644,$blob,$prefix$name"
  done
  GIT_AUTHOR_NAME="github-actions[bot]" GIT_AUTHOR_EMAIL="$bot" \
    GIT_COMMITTER_NAME="github-actions[bot]" GIT_COMMITTER_EMAIL="$bot" \
    git -C "$top" commit-tree "$(git -C "$top" write-tree)" -p HEAD -m "$subject"
}

publish() {
  local in=$work/in marker versions closed head made number json out title default
  default=$(gh api "repos/$REPO" --jq .default_branch | tr -d '\r')
  [ "$BASE_BRANCH" = "$default" ] ||
    refused "Run this workflow on $default. From another branch, that branch would end up in the pull request."
  accept "$in"
  versions=$(while read -r name old new; do
    if listed "$name" "$old" "$new"; then echo "$name $new"; fi
  done <"$in/packages" | LC_ALL=C sort)
  [ -n "$versions" ] || refused "The update holds no package list."
  marker="<!-- rattlery-update $(sha256sum <<<"$versions" | cut -c1-64) -->"
  report "$in" "$marker" >"$work/body.md"
  cat "$work/body.md" >>"$GITHUB_STEP_SUMMARY"
  closed=$(pulls closed)
  if jq -e --arg marker "$marker" 'any(.[]; .merged_at == null and ((.body // "") | contains($marker)))' \
    <<<"$closed" >/dev/null; then
    echo "::notice::A pull request for these versions was closed, so no new one is opened."
    return
  fi
  head=$(remote ls-remote origin "refs/heads/$branch" | cut -f1)
  if [ -n "$head" ]; then
    remote fetch -q --depth=1 origin "$head"
    # An amend or rebase keeps the author, never the committer.
    if [ "$(git -C "$pkg" log -1 --format='%ce|%ae|%s' "$head")" != "$bot|$bot|$subject" ]; then
      echo "::warning::$branch has a commit from someone else, so it was left as it is. Delete the branch to get new updates, after merging it if you want that commit."
      return
    fi
  fi
  made=$(commit "$in")
  remote push -q --force-with-lease="refs/heads/$branch:$head" origin "$made:refs/heads/$branch" ||
    refused "Could not push $branch: see the error above. A ruleset may forbid it, or the job lacks contents: write."
  number=$(pulls open | jq -r '.[0].number // empty' | tr -d '\r')
  title="Update Rattle packages${slug:+ in $slug}"
  json=$(jq -Rs --arg title "$title" '{title: $title, body: .}' "$work/body.md")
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
  change) change ;;
  check) check ;;
  publish) publish ;;
  *)
    echo "usage: update.sh change|check|publish" >&2
    exit 2
    ;;
esac
