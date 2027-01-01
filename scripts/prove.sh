#!/usr/bin/env bash
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/badges.sh"
. "$(dirname "${BASH_SOURCE[0]}")/cutoff.sh"
. "$(dirname "${BASH_SOURCE[0]}")/cached.sh"
output=${GITHUB_OUTPUT:-/dev/null}

min=${MIN_PROVED:-0}
if ! [[ $min =~ ^[0-9]+$ ]]; then
  echo "min-proved must be a whole number: $min" >&2
  exit 1
fi

dir=$(cd "${PACKAGE_PATH:-.}" && pwd)
root=$dir
while [ ! -f "$root/MODULE.bazel" ] && [ "$root" != "$(dirname "$root")" ]; do
  root=$(dirname "$root")
done

if [ -f "$root/MODULE.bazel" ]; then
  if [ -z "${RATTLE_WORKSPACE:-}" ]; then
    echo "this toolchain has no Bazel workspace: use 0.1.1 or newer" >&2
    exit 1
  fi
  cp "$root/MODULE.bazel" "$RUNNER_TEMP/MODULE.bazel.orig"
  trap 'cp "$RUNNER_TEMP/MODULE.bazel.orig" "$root/MODULE.bazel"' EXIT
  awk '
    /^(local_path|git|archive)_override\(/ { inside = 1; block = "" }
    inside {
      block = block $0 "\n"
      if ($0 ~ /\)/) {
        inside = 0
        if (block !~ /module_name *= *"rattle"/) printf "%s", block
      }
      next
    }
    { print }
  ' "$RUNNER_TEMP/MODULE.bazel.orig" >"$root/MODULE.bazel"
  # rtly joins this path onto the workspace folder, so it has to be relative.
  printf '\nlocal_path_override(module_name = "rattle", path = "%s")\n' \
    "$(realpath --relative-to="$root" "$RATTLE_WORKSPACE")" >>"$root/MODULE.bazel"
  if [ ! -f "$root/.bazelversion" ] && [ -f "$RATTLE_WORKSPACE/.bazelversion" ]; then
    USE_BAZEL_VERSION=$(<"$RATTLE_WORKSPACE/.bazelversion")
    export USE_BAZEL_VERSION
  fi
fi

cached_bazel

# rtly before 0.11 has no --json here and prints JSON without it.
json=
report=
help=$(rtly claims --help 2>/dev/null || true)
if [[ $help == *--json* ]]; then
  json=--json
fi
if [[ $help == *--report* ]]; then
  report=--report
fi

proof_report() {
  [ -n "$report" ] || return 0
  local at=$dir out=${GITHUB_STEP_SUMMARY:-/dev/null}
  if [ -f "$root/MODULE.bazel" ]; then
    at=$root
  else
    while [ ! -f "$at/antt-project.json" ] && [ ! -f "$at/rattlery.json" ] && [ "$at" != "$(dirname "$at")" ]; do
      at=$(dirname "$at")
    done
  fi
  at=$at/.rtly/report/report.md
  if [ ! -f "$at" ]; then
    echo "::warning::rtly claims wrote no proof report, see the log of this step."
    return 0
  fi
  # GitHub drops a job summary over 1 MiB.
  {
    echo
    head -c 500000 "$at"
    [ "$(wc -c <"$at")" -le 500000 ] || printf '\n\nThe report is cut here.\n'
  } >>"$out"
}

# A cut line can split a secret, which GitHub then no longer masks, so a long one is left out whole.
# The log holds package text, so the summary shows it escaped inside <pre>, never as Markdown.
last_lines() {
  local lines
  lines=$(LC_ALL=C sed $'s/\x1b\\[[0-9;]*m//g' "$RUNNER_TEMP/claims.err" | LC_ALL=C tr -d '\000-\010\013-\037\177' |
    tail -n 20 | LC_ALL=C awk 'length > 2000 { $0 = "(long line left out)" } 1' | sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g')
  [ -n "$lines" ] || return 0
  printf '\nThe last lines of the log:\n\n<pre>\n%s\n</pre>\n' "$lines"
}

# The runner obeys "::" lines in the log, so it is told to ignore them while package text is printed.
stop=$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')
echo "::stop-commands::$stop" >&2
failed=
rtly claims ${json:+"$json"} ${report:+"$report"} "$dir" 2>&1 >"$RUNNER_TEMP/claims.json" | tee "$RUNNER_TEMP/claims.err" >&2 || failed=1
# The newline ends a last line the proof left open.
printf '\n::%s::\n' "$stop" >&2

if [ -n "$failed" ]; then
  why=$(cut_off "$RUNNER_TEMP/claims.err")
  if [ -n "$why" ]; then
    text="**The proofs were not checked:** $(reason "$why"). This says nothing about the proofs."
    echo "::warning::The proofs were not checked: $(reason "$why")."
    printf '## Rattle proofs\n\n%s The log of this step says more.\n' "$text" >>"$GITHUB_STEP_SUMMARY"
  elif grep -q 'there is no rattle_library' "$RUNNER_TEMP/claims.err" &&
    ! grep -q 'there is no rattle_library //' "$RUNNER_TEMP/claims.err"; then
    echo "label=proofs: none" >>"$output"
    printf '## Rattle proofs\n\n**Nothing was checked:** rtly found no rattle_library to claim. The log of this step says more.\n' >>"$GITHUB_STEP_SUMMARY"
    proof_report
  else
    echo "label=proofs: failed" >>"$output"
    {
      printf '## Rattle proofs\n\nThe build or a proof failed. The log of this step says where.\n'
      last_lines
    } >>"$GITHUB_STEP_SUMMARY"
    proof_report
  fi
  exit 1
fi

total=$(jq '.properties | length' "$RUNNER_TEMP/claims.json")
proved=$(jq '[.properties[] | select(.status == "proved")] | length' "$RUNNER_TEMP/claims.json")
line="$proved of $total properties proved"
echo "$line"
{
  printf '## Rattle proofs\n\n%s\n\n' "$line"
  jq -r '(.properties[] | select(.status != "proved") | "- `\(.name)` (\(.status))"),
    (.unproved_modules[]? | "- unproved module `\(.)`"),
    (.properties[] | select(.status == "proved") | "- `\(.name)` (proved)")' "$RUNNER_TEMP/claims.json"
  name=$(jq -r '.name // empty' "$dir/rattlery.json" 2>/dev/null || true)
  if [[ $name =~ ^([a-z0-9._-]+/)+[a-z0-9-]+$ ]]; then
    printf '\nBadges for your README, once the package is published:\n\n'
    badges "$name"
  fi
} >>"$GITHUB_STEP_SUMMARY"
proof_report

label=partial
if [ "$total" -eq 0 ]; then
  label=none
elif [ "$proved" -eq "$total" ] && jq -e '(.unproved_modules // []) == []' "$RUNNER_TEMP/claims.json" >/dev/null; then
  label=proved
fi
printf 'proved=%s\ntotal=%s\nlabel=proofs: %s\n' "$proved" "$total" "$label" >>"$output"

if [ "$proved" -lt "$min" ]; then
  echo "$line, fewer than min-proved $min" >&2
  exit 1
fi
