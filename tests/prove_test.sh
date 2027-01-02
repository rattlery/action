#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/tc/bin" "$tmp/tc/src/rattle" "$tmp/proj/pkg" "$tmp/run"
touch "$tmp/tc/bin/rattle"
echo 9.3.1 >"$tmp/tc/src/rattle/.bazelversion"

# jq writes CRLF on Windows.
printf '#!/usr/bin/env bash\nset -o pipefail\n"%s" "$@" | tr -d "\\r"\n' "$(command -v jq)" >"$tmp/bin/jq"
printf '#!/usr/bin/env bash\necho "$*" >>"%s/bazel.log"\n' "$tmp" >"$tmp/bin/bazel"
cat >"$tmp/bin/rtly" <<EOF
#!/usr/bin/env bash
if [ "\$1" = toolchain ]; then
  if [ "\$3" = --help ]; then
    echo "Usage: rtly toolchain install [--json] \${OLD:-[--bazelrc <file>]}"
    exit 0
  fi
  echo "\$*" >"$tmp/toolchain.args"
  echo "\$HOME" >"$tmp/toolchain.home"
  # Like rtly, a reply with a warning is laid out over several lines.
  if [[ " \$* " == *" --bazelrc "* ]]; then
    printf '{\n  "bin": "$tmp/tc/bin",\n  "dir": "$tmp/tc",\n  "warnings": [\n    "outside"\n  ],\n  "workspace": "$tmp/tc/src/rattle"\n}\n'
  else
    echo '{"dir":"$tmp/tc","bin":"$tmp/tc/bin","workspace":"$tmp/tc/src/rattle"}'
  fi
  exit 0
fi
if [ "\$2" = --help ]; then
  echo "Usage: rtly claims [--json] \${REPORTS:+[--report] }[dir]"
  exit 0
fi
echo "\$*" >>"$tmp/claims.log"
if [[ " \$* " == *" --report "* ]] && [ -z "\${NOREPORT:-}" ]; then
  mkdir -p "$tmp/proj/.rtly/report"
  echo "# The proof report" >"$tmp/proj/.rtly/report/report.md"
fi
cp "$tmp/proj/MODULE.bazel" "$tmp/seen.bazel"
echo "\${USE_BAZEL_VERSION:-}" >"$tmp/version"
bazel --ignore_all_rc_files build //pkg
bazel shutdown
[ -z "\${BROKEN:-}" ] || { echo "\${SAYS:-}" >&2; exit 1; }
[ "\$2" = --json ] || { echo "Claims: 2, proved: 1. rtly claims --json prints each one."; exit 0; }
[ -z "\${CLAIMS:-}" ] || { echo "\$CLAIMS"; exit 0; }
echo '{"properties":[{"name":"a","status":"proved"},{"name":"b","status":"assumed"}],"unproved_modules":["m"]}'
EOF
chmod +x "$tmp/bin/"*
export PATH="$tmp/bin:$PATH"

module='module(name = "p")
git_override(
    module_name = "other",
)
local_path_override(
    module_name = "rattle",
    path = "../rattle-src/rattle",
)'
printf '%s\n' "$module" >"$tmp/proj/MODULE.bazel"

fail=0
check() {
  local want=$1 got=$2 label=$3
  if [ "$want" != "$got" ]; then
    echo "FAIL $label: want [$want] got [$got]" >&2
    fail=1
  fi
}
prove() {
  : >"$tmp/run/summary"
  : >"$tmp/run/output"
  env RUNNER_TEMP="$tmp/run" GITHUB_STEP_SUMMARY="$tmp/run/summary" PACKAGE_PATH="$tmp/proj/pkg" \
    GITHUB_OUTPUT="$tmp/run/output" RATTLE_WORKSPACE="$tmp/tc/src/rattle" "$@" bash "$here/scripts/prove.sh" >"$tmp/run/out" 2>&1
  echo $?
}
status() { prove "$@" || true; }
set +e

env PACKAGE_PATH="$tmp/proj" GITHUB_PATH="$tmp/path" GITHUB_OUTPUT="$tmp/output" bash "$here/scripts/toolchain.sh"
check 0 $? toolchain
check "$tmp/tc/bin" "$(cat "$tmp/path")" toolchain-path
prefix=rtly-bazel-Linux-tc-9.3.1-
check "workspace=$tmp/tc/src/rattle restore-key=$prefix cache-key=${prefix}none-$(date -u +%G%V)" \
  "$(paste -sd' ' "$tmp/output")" toolchain-output
echo 8.5.0 >"$tmp/proj/.bazelversion"
echo lock >"$tmp/proj/rtly.lock"
env PACKAGE_PATH="$tmp/proj/pkg" GITHUB_PATH="$tmp/path" GITHUB_OUTPUT="$tmp/locked" bash "$here/scripts/toolchain.sh"
check "cache-key=rtly-bazel-Linux-tc-8.5.0-$(sha256sum "$tmp/proj/rtly.lock" | cut -c1-16)" \
  "$(tail -n 1 "$tmp/locked")" project-key
rm "$tmp/proj/.bazelversion" "$tmp/proj/rtly.lock"

mkdir -p "$tmp/home"
printf 'build --jobs=2 \\' >"$tmp/linked.bazelrc"
ln -s "$tmp/linked.bazelrc" "$tmp/home/.bazelrc"
cp "$tmp/linked.bazelrc" "$tmp/bazelrc.orig"
linked() { if [ -L "$tmp/home/.bazelrc" ]; then echo link; else echo copy; fi; }
link=$(linked)
echo 'try-import %workspace%/user.bazelrc' >"$tmp/proj/.bazelrc"
job() {
  : >"$tmp/env"
  : >"$tmp/path"
  env -u USE_BAZEL_VERSION HOME="$tmp/home" RUNNER_TEMP="$tmp/run" PACKAGE_PATH="$tmp/proj/pkg" GITHUB_PATH="$tmp/path" \
    GITHUB_OUTPUT="$tmp/job" GITHUB_ENV="$tmp/env" TOOLCHAIN=true "$@" bash "$here/scripts/toolchain.sh" >"$tmp/job.out" 2>&1
  echo $?
}
rc() { sed 's/.* --bazelrc //' "$tmp/toolchain.args"; }
ours() { grep ' # rattlery-action$' "$(rc)" | paste -sd'|'; }
lines="common --disk_cache=$tmp/home/.cache/rtly-bazel/disk # rattlery-action"
lines+="|common --repository_cache=$tmp/home/.cache/rtly-bazel/repos # rattlery-action"
check 0 "$(job)" job-toolchain
check "$tmp/run" "$(dirname "$(dirname "$(rc)")")" job-rc-in-job-folder
check "$lines" "$(ours)" job-cache-lines
check USE_BAZEL_VERSION=9.3.1 "$(cat "$tmp/env")" job-bazel-version
shim=$(tail -n 1 "$tmp/path")
: >"$tmp/bazel.log"
"$shim/bazel" test //...
"$shim/bazel" --version
check "--bazelrc=$(rc) test //...|--version" "$(paste -sd'|' "$tmp/bazel.log")" job-bazel-reads-rc
for first in --strict --migrate --bisect=1..2; do
  : >"$tmp/bazel.log"
  "$shim/bazel" "$first" build "a b"
  check "$first --bazelrc=$(rc) build a b" "$(cat "$tmp/bazel.log")" "job-first-flag $first"
done
check 1 "$(grep -c '^Do not add the try-import line above to .bazelrc' "$tmp/job.out")" job-advice
check "$link" "$(linked)" job-home-is-same-link
check yes "$(cmp -s "$tmp/home/.bazelrc" "$tmp/bazelrc.orig" && cmp -s "$tmp/linked.bazelrc" "$tmp/bazelrc.orig" && echo yes)" job-home-untouched
check no "$([ -e "$tmp/proj/user.bazelrc" ] && echo yes || echo no)" job-project-untouched
check 0 "$(job TOOLCHAIN=TRUE CACHE=FALSE)" job-cache-off
check "common --disk_cache= # rattlery-action" "$(ours)" job-cache-off-lines
check "$tmp/home" "$(cat "$tmp/toolchain.home")" job-cache-off-keeps-home
for pin in "$tmp/proj/.bazeliskrc" "$tmp/home/.bazeliskrc"; do
  echo 'USE_BAZEL_VERSION=8.5.0' >"$pin"
  check 0 "$(job)" job-bazeliskrc
  check "" "$(cat "$tmp/env")" job-bazeliskrc-wins
  check "restore-key=${prefix/9.3.1/8.5.0}" "$(tail -n 2 "$tmp/job" | head -n 1)" job-bazeliskrc-key
  rm "$pin"
done
echo 8.5.0 >"$tmp/proj/.bazelversion"
check 0 "$(job)" job-own-bazel
check "" "$(cat "$tmp/env")" job-own-bazel-version
rm "$tmp/proj/.bazelversion" "$tmp/proj/.bazelrc"
check 1 "$(job OLD=old)" job-old-rtly
check "toolchain: true needs rtly 0.16.0 or newer: set the version input to v0.16.0 or later" \
  "$(cat "$tmp/job.out")" job-old-rtly-line
env HOME="$tmp/home" PACKAGE_PATH="$tmp/proj" GITHUB_PATH="$tmp/path" GITHUB_OUTPUT="$tmp/job" bash "$here/scripts/toolchain.sh"
check "toolchain install --json" "$(cat "$tmp/toolchain.args")" prove-only-leaves-rc
# REAL_RTLY names an rtly 0.16.0 or newer, which downloads the toolchain from the hub.
if [ -n "${REAL_RTLY:-}" ]; then
  mkdir -p "$tmp/real" "$tmp/realhome"
  ln -s "$REAL_RTLY" "$tmp/real/rtly"
  real() {
    : >"$tmp/path"
    env -u USE_BAZEL_VERSION -u RATTLE_HOME PATH="$tmp/real:$PATH" HOME="$tmp/realhome" RUNNER_TEMP="$tmp/run" \
      PACKAGE_PATH="$tmp/proj" GITHUB_PATH="$tmp/path" GITHUB_OUTPUT="$tmp/job" GITHUB_ENV="$tmp/env" \
      TOOLCHAIN=true "$@" bash "$here/scripts/toolchain.sh" >"$tmp/job.out" 2>&1 || { cat "$tmp/job.out" >&2; return 1; }
    cat "$(tail -n 1 "$tmp/path")/rattle.bazelrc"
  }
  got=$(real CACHE=false)
  check 0 $? real-cache-off
  check 2 "$(wc -l <<<"$got")" real-cache-off-lines
  check 0 "$(grep -c 'disk_cache=[^ ]' <<<"$got")" real-cache-off-no-disk
  check yes "$([ -f "$tmp/realhome/.rattle/.rtly/checkpoint" ] && echo yes)" real-cache-off-home
  got=$(real)
  check 0 $? real-toolchain
  check 1 "$(grep -c -- '--override_module=rattle=.* # rtly$' <<<"$got")" real-override
  check yes "$([ -d "$tmp/realhome/.rattle/toolchains" ] && echo yes)" real-home
fi
check yes "$([ -f "$tmp/tc/src/rattle/build/rattle" ] && echo yes)" compiler-placed

memory() {
  echo "MemTotal: $1 kB" >"$tmp/meminfo"
  env HOME="$tmp/mem" MEMINFO="$tmp/meminfo" "${@:2}" bash "$here/scripts/memory.sh"
}
warning="::warning::This machine has 7.6 GB of memory and proving the standard library needs about 16 GB,"
warning+=" so GitHub may cut the job off. Use a runner with 16 GB, or a public repository."
check "$warning" "$(memory 8000000)" memory-low
check "" "$(memory 16000000)" memory-enough
mkdir -p "$tmp/mem/.cache/rtly-bazel/disk/ac"
check "" "$(memory 8000000)" memory-cache-restored
check "$warning" "$(memory 8000000 CACHE=false)" memory-cache-off

mkdir -p "$tmp/fake" "$tmp/room"
cat >"$tmp/fake/df" <<'SH'
#!/usr/bin/env bash
gb=$START
for d in usr/local/lib/android usr/local/.ghcup usr/share/dotnet; do [ -d "$ROOM_ROOT/$d" ] || gb=$((gb + 5)); done
printf 'h\nfs 0 0 %s\n' $((gb * 1048576))
SH
printf '#!/usr/bin/env bash\nshift\nexec "$@"\n' >"$tmp/fake/sudo"
chmod +x "$tmp/fake/df" "$tmp/fake/sudo"
room() {
  rm -rf "$tmp/img"
  mkdir -p "$tmp/img/usr/local/lib/android" "$tmp/img/usr/local/.ghcup" "$tmp/img/usr/share/dotnet"
  env PATH="$tmp/fake:$PATH" HOME="$tmp/room" ROOM_ROOT="$tmp/img" RUNNER_OS=Linux RUNNER_ENVIRONMENT=github-hosted \
    START=13 PROVES=true "$@" bash "$here/scripts/room.sh" | sed 's/ in [0-9]* s / /'
}
kept() { (cd "$tmp/img/usr" && ls -d local/lib/android local/.ghcup share/dotnet 2>/dev/null | paste -sd' '); }
all="local/.ghcup local/lib/android share/dotnet"
made="Made room: removed"
check "$made Android SDK, Haskell, which freed 10 GB (23 GB free). free-disk: false keeps them." "$(room)" room-made
room >/dev/null
check share/dotnet "$(kept)" room-only-until-enough
check "$made Android SDK, Haskell, .NET, which freed 15 GB (16 GB free). free-disk: false keeps them." \
  "$(room START=1)" room-dotnet-last
for off in START=21 RUNNER_ENVIRONMENT=self-hosted FREE_DISK=false PROVES=false RUNNER_OS=macOS; do
  check "" "$(room "$off")" "room-silent $off"
  check "$all" "$(kept)" "room-kept $off"
done
mkdir -p "$tmp/room/.cache/rtly-bazel/disk/ac"
check "" "$(room)" room-cache-restored
check "$made" "$(room CACHE=false | cut -c1-18)" room-cache-off
check "$made" "$(room FREE_DISK=true PROVES=false | cut -c1-18)" room-always-plain-install
check "$made" "$(room FREE_DISK=TRUE | cut -c1-18)" room-always-cache-restored
for off in START=21 RUNNER_ENVIRONMENT=self-hosted; do
  check "" "$(room FREE_DISK=true "$off")" "room-always-silent $off"
done
check 1 "$(room FREE_DISK=yes | wc -l | tr -d ' ')" room-unknown-value-is-auto-cache
rm -r "$tmp/room/.cache"
check "::warning::free-disk must be auto, true or false, so auto is used: yes" "$(room FREE_DISK=yes | head -n 1)" \
  room-unknown-value-warns

check 0 "$(status)" passes
check "1 of 2 properties proved" "$(grep -m1 'properties proved' "$tmp/run/out")" count
check '## Rattle proofs|1 of 2 properties proved|- `b` (assumed)|- unproved module `m`|- `a` (proved)' \
  "$(grep . "$tmp/run/summary" | paste -sd'|')" summary
outputs() { paste -sd' ' "$tmp/run/output"; }
check "proved=1 total=2 label=proofs: partial" "$(outputs)" outputs-partial
check 1 "$(grep -c 'module_name = "rattle"' "$tmp/seen.bazel")" one-override
check 'local_path_override(module_name = "rattle", path = "../tc/src/rattle")' "$(tail -n 1 "$tmp/seen.bazel")" relative
check 1 "$(grep -c '"other"' "$tmp/seen.bazel")" other-override-kept
check "$module" "$(cat "$tmp/proj/MODULE.bazel")" restored
check 9.3.1 "$(cat "$tmp/version")" bazel-version
check 1 "$(grep -c -- '//pkg --disk_cache=' "$tmp/bazel.log")" cached-build
# A self-hosted runner's user has a cache of their own, which must never be uploaded.
check 1 "$(grep -c -- "--disk_cache=$HOME/.cache/rtly-bazel/disk " "$tmp/bazel.log")" action-only-disk-cache
check 0 "$(grep -c -- '.cache/rtly/' "$here/action.yml")" uploads-only-its-own
check 1 "$(grep -cx shutdown "$tmp/bazel.log")" other-commands-untouched
: >"$tmp/bazel.log"
check 0 "$(status CACHE=false)" cache-off
check 0 "$(grep -c -- --disk_cache "$tmp/bazel.log")" cache-off-flags

reported() { grep -cx '# The proof report' "$tmp/run/summary" || true; }
rm -f "$tmp/claims.log"
check 0 "$(status)" old-rtly-passes
check 0 "$(grep -c -- --report "$tmp/claims.log")" old-rtly-no-flag
check 0 "$(reported)" old-rtly-no-report
rm -f "$tmp/claims.log"
check 0 "$(status REPORTS=1)" report-passes
check "claims --json --report $tmp/proj/pkg" "$(cat "$tmp/claims.log")" report-command
check 1 "$(reported)" report-in-summary
check 1 "$(status REPORTS=1 BROKEN=1)" report-build-fails
check 1 "$(reported)" report-after-failure
check 1 "$(status REPORTS=1 BROKEN=1 SAYS='rtly: there is no rattle_library')" no-library-fails
check 1 "$(grep -c '^\*\*Nothing was checked:' "$tmp/run/summary")" no-library-said
check 0 "$(grep -c 'proof failed' "$tmp/run/summary")" no-library-not-a-failed-proof
check 1 "$(status REPORTS=1 BROKEN=1 SAYS='rtly: there is no rattle_library //a:b')" missing-library-fails
check 1 "$(grep -c 'proof failed' "$tmp/run/summary")" missing-library-is-a-failure
rm -rf "$tmp/proj/.rtly"
check 0 "$(status REPORTS=1 NOREPORT=1)" no-report-passes
check 0 "$(reported)" no-report-none
check 1 "$(grep -c '::warning::rtly claims wrote no proof report' "$tmp/run/out")" no-report-warns

check 0 "$(status MIN_PROVED=1)" min-met
check 1 "$(status MIN_PROVED=2)" min-missed
check 1 "$(status MIN_PROVED=two)" min-invalid
check 1 "$(status BROKEN=1)" build-fails
check 1 "$(grep -c 'proof failed' "$tmp/run/summary")" failure-summary
check "label=proofs: failed" "$(status BROKEN=1 >/dev/null; outputs)" outputs-failed
hostile=$'\x1b[31m</pre> [x](y) ``` & done\x1b[0m\r'
check 1 "$(status BROKEN=1 "SAYS=$hostile")" log-in-summary-fails
check '&lt;/pre&gt; [x](y) ``` &amp; done' "$(grep -F '[x]' "$tmp/run/summary")" log-escaped
check 1 "$(grep -cx '</pre>' "$tmp/run/summary")" log-closed-once
long=$(printf '%2001s' '' | tr ' ' x)
wide="$(printf '%990s' '' | tr ' ' x)é&<é"
check 1 "$(status BROKEN=1 "SAYS=$long"$'\n'"$wide")" long-log-fails
check 1 "$(grep -cx '(long line left out)' "$tmp/run/summary")" long-line-left-out
check 0 "$(grep -c 'xxxx$' "$tmp/run/summary")" long-line-not-cut
check 1 "$(grep -cxF "${wide%é&<é}é&amp;&lt;é" "$tmp/run/summary")" wide-line-whole
guard() { sed -n 's/^::stop-commands:://p' "$tmp/run/out"; }
guarded() { awk -v t="$(guard)" '$0 == "::stop-commands::" t {on=1} $0 == "::" t "::" {on=0} on && /^::error::x/ {n++} /^::error::x/ {all++} END {print n+0 "/" all+0 "/" on+0}' "$tmp/run/out"; }
check 1 "$(status BROKEN=1 "SAYS=::error::x")" commands-in-log-fail
check 1/1/0 "$(guarded)" commands-off-in-failed-log
first=$(guard)
check 32 "${#first}" command-token
check 0 "$(status)" commands-back-after-success
check 1 "$(grep -cx "::$(guard)::" "$tmp/run/out")" commands-back-after-success-line
check no "$([ "$(guard)" = "$first" ] && echo yes || echo no)" command-token-fresh
while IFS='|' read -r said why; do
  check 1 "$(status BROKEN=1 "SAYS=$said")" "cut-off exit $why"
  check "" "$(outputs)" "cut-off no label $why"
  check 1 "$(grep -cF "**The proofs were not checked:** $why. This says nothing about the proofs." "$tmp/run/summary")" \
    "cut-off summary $why"
  check 1 "$(grep -cF "$said" "$tmp/run/out")" "cut-off log $why"
done <<'CUT'
ERROR: Writing file std.theorem failed: No space left on device|the runner ran out of disk space
java.lang.OutOfMemoryError: Java heap space|the runner ran out of memory
ERROR: java.io.IOException: Error downloading [https://example.com/x.tar.gz]|a download failed
CUT
# Whole logs: a proof error always makes a failure, and quoted code or test output decides nothing.
. "$here/scripts/cutoff.sh"
refused='error: postcondition does not hold
  --> src/lib.rat:12:9
12 |         return Err("Connection refused");
   |                ^^^ java.lang.OutOfMemoryError, No space left on device (os error 28)
ERROR: Build did NOT complete successfully'
fetch='ERROR: java.io.IOException: Error downloading [https://example.com/x.tar.gz]: connect timed out
ERROR: Build did NOT complete successfully'
full="error: no checked file could be written for module std'1: std.theorem.cache: No space left on device (os error 28)"
printed='==================== Test output for //:prints:
ERROR: Connection refused
java.lang.OutOfMemoryError
error: No space left on device
================================================================================
ERROR: Build did NOT complete successfully'
logged() {
  printf '%s\n' "${@:2}" >"$tmp/cut.log"
  check "$1" "$(cut_off "$tmp/cut.log")" "log $case"
}
case=quoted-source logged "" "$refused"
case=cut-off logged network "rtly: The Bazel build failed. Its first error is below." "exit status 1: $fetch"
case=proof-and-cut-off logged "" "$refused" "$fetch"
case=proof-and-full-disk logged "" "$full" "exit status 1: error[E01]: assertion failed"
case=full-disk logged disk "exit status 1: $full" "ERROR: Build did NOT complete successfully"
case=test-prints logged "" "$printed"
case=test-prints-then-cut-off logged network "$printed" "$fetch"
case=printed-outside-bazel logged "" "Connection refused" "    ERROR: Connection refused" "12 | No space left on device"
check "proved=1 total=1 label=proofs: proved" \
  "$(status 'CLAIMS={"properties":[{"name":"a","status":"proved"}]}' >/dev/null; outputs)" outputs-proved
check "proved=0 total=0 label=proofs: none" \
  "$(status 'CLAIMS={"properties":[]}' >/dev/null; outputs)" outputs-none
for name in github.com/acme/widgets acme/widgets; do
  echo "{\"name\":\"$name\"}" >"$tmp/proj/pkg/rattlery.json"
  status >/dev/null
  check 1 "$(grep -cF "](https://rattlery.dev/packages/$name)" "$tmp/run/summary")" "badge $name"
done
echo '{"name":"x) <b>"}' >"$tmp/proj/pkg/rattlery.json"
status >/dev/null
check 0 "$(grep -c 'rattlery.dev' "$tmp/run/summary")" bad-name-no-badge
check 1 "$(status RATTLE_WORKSPACE=)" no-workspace

exit $fail
