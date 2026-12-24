#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/tc/bin" "$tmp/tc/src/rattle" "$tmp/proj/pkg" "$tmp/run"
touch "$tmp/tc/bin/rattle"
echo 9.3.1 >"$tmp/tc/src/rattle/.bazelversion"

# jq writes CRLF on Windows.
printf '#!/usr/bin/env bash\n"%s" "$@" | tr -d "\\r"\n' "$(command -v jq)" >"$tmp/bin/jq"
printf '#!/usr/bin/env bash\necho "$*" >>"%s/bazel.log"\n' "$tmp" >"$tmp/bin/bazel"
cat >"$tmp/bin/rtly" <<EOF
#!/usr/bin/env bash
if [ "\$1" = toolchain ]; then
  echo '{"dir":"$tmp/tc","bin":"$tmp/tc/bin","workspace":"$tmp/tc/src/rattle"}'
  exit 0
fi
if [ "\$2" = --help ]; then
  echo "Usage: rtly claims [--json] [dir]"
  exit 0
fi
cp "$tmp/proj/MODULE.bazel" "$tmp/seen.bazel"
echo "\${USE_BAZEL_VERSION:-}" >"$tmp/version"
bazel --ignore_all_rc_files build //pkg
bazel shutdown
[ -z "\${BROKEN:-}" ] || exit 1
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
check "workspace=$tmp/tc/src/rattle restore-key=$prefix cache-key=${prefix}none" \
  "$(paste -sd' ' "$tmp/output")" toolchain-output
echo 8.5.0 >"$tmp/proj/.bazelversion"
echo lock >"$tmp/proj/rtly.lock"
env PACKAGE_PATH="$tmp/proj/pkg" GITHUB_PATH="$tmp/path" GITHUB_OUTPUT="$tmp/locked" bash "$here/scripts/toolchain.sh"
check "cache-key=rtly-bazel-Linux-tc-8.5.0-$(sha256sum "$tmp/proj/rtly.lock" | cut -c1-16)" \
  "$(tail -n 1 "$tmp/locked")" project-key
rm "$tmp/proj/.bazelversion" "$tmp/proj/rtly.lock"
check yes "$([ -f "$tmp/tc/src/rattle/build/rattle" ] && echo yes)" compiler-placed

check 0 "$(status)" passes
check "1 of 2 properties proved" "$(head -n 1 "$tmp/run/out")" count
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

check 0 "$(status MIN_PROVED=1)" min-met
check 1 "$(status MIN_PROVED=2)" min-missed
check 1 "$(status MIN_PROVED=two)" min-invalid
check 1 "$(status BROKEN=1)" build-fails
check 1 "$(grep -c 'proof failed' "$tmp/run/summary")" failure-summary
check "label=proofs: failed" "$(status BROKEN=1 >/dev/null; outputs)" outputs-failed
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
