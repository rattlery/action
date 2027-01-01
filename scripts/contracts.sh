#!/usr/bin/env bash
set -euo pipefail
here=$(dirname "${BASH_SOURCE[0]}")
. "$here/package.sh"
. "$here/diff.sh"
. "$here/mute.sh"
report=$RUNNER_TEMP/contracts.md
work=$RUNNER_TEMP/contracts
rm -rf "$report" "$work"

# With fail_on_weaker on, rtly diff exits 8 and still prints the changes.
gated() {
  local pkg=$1 rc=0
  shift
  (cd "$pkg" && rtly diff "$@" --json) || rc=$?
  [ "$rc" -eq 8 ] || return "$rc"
  : >"$work/weaker"
}

own() {
  local pkg=$1 base=$2 out
  if [ ! -f "$RUNNER_TEMP/claims.json" ]; then
    echo "Your own contracts were not compared: set prove: true."
    return
  fi
  if [ -d "$base" ]; then
    if ! RUNNER_TEMP="$work/run" PACKAGE_PATH="$base" GITHUB_OUTPUT=/dev/null \
      GITHUB_STEP_SUMMARY=/dev/null MIN_PROVED=0 bash "$here/prove.sh" >&2; then
      echo "Your own contracts were not compared: the base branch does not build."
      return
    fi
  else
    echo '{"properties":[]}' >"$work/run/claims.json"
  fi
  if ! out=$(muted gated "$pkg" --claims "$work/run/claims.json" "$RUNNER_TEMP/claims.json"); then
    echo "Your own contracts were not compared: \`rtly diff --claims\` needs rtly 0.14 or newer, see the log of this step."
    return
  fi
  out=$(render --argjson new true <<<"$out")
  if [ -z "$out" ]; then
    echo "No contract changes in this package."
  else
    printf '<pre>\n%s\n</pre>\n' "$out"
  fi
}

dependencies() {
  local pkg=$1 base=$2 before after name new old out changes text=
  [ -d "$base" ] || return 0
  if ! before=$(muted locked "$base") || ! after=$(muted locked "$pkg"); then
    echo "Dependency updates were not compared: rtly.lock could not be read."
    return
  fi
  while read -r name new; do
    old=$(awk -v n="$name" '$1 == n { print $2 }' <<<"$before")
    [ -n "$old" ] && [ "$old" != "$new" ] || continue
    safe "$name" "$old" "$new" || continue
    if out=$(muted gated "$pkg" "$name" "$old" "$new") &&
      changes=$(render --argjson new false <<<"$out"); then
      [ -z "$changes" ] || text+="$name $old to $new"$'\n'"$changes"$'\n'
    else
      text+="$name $old to $new: could not be compared"$'\n'
    fi
  done <<<"$after"
  if [ -n "$text" ]; then
    printf '\n### Dependency updates that change a contract\n\n<pre>\n%s</pre>\n' "$text"
  fi
}

compare() {
  local pkg prefix base
  pkg=$(cd "${PACKAGE_PATH:-.}" && pwd)
  mkdir -p "$work/run"
  prefix=$(git -C "$pkg" rev-parse --show-prefix)
  git -C "$pkg" cat-file -e "$BASE_SHA^{commit}" 2>/dev/null ||
    git -C "$pkg" fetch -q --depth=1 origin "$BASE_SHA"
  git -C "$pkg" worktree add -q --force --detach "$work/tree" "$BASE_SHA"
  base=$work/tree/$prefix
  {
    printf '## Contract changes in %s at %s, against the base branch\n\n' "$title" "$commit"
    own "$pkg" "$base"
    dependencies "$pkg" "$base"
  } >"$work/report.md"
  mv "$work/report.md" "$report"
  cat "$report" >>"$GITHUB_STEP_SUMMARY"
}

# It fails the job only for fail_on_weaker. A subshell keeps set -e on inside compare.
set +e
(
  set -e
  compare
)
rc=$?
[ "$rc" -eq 0 ] || echo "::warning::The contract comparison did not run, see this step's log."
if [ -f "$work/weaker" ]; then
  echo "::error::A contract got weaker or lost its proof, and fail_on_weaker in rtly.toml is on. The contract changes above say which."
  exit 8
fi
exit 0
