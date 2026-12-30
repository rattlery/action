#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/run" "$tmp/proj/pkg" "$tmp/home"

printf '#!/usr/bin/env bash\necho "$*" >>"%s/bazel.log"\n' "$tmp" >"$tmp/bin/bazel"
cat >"$tmp/bin/rtly" <<EOF
#!/usr/bin/env bash
echo "\$* in \$(basename "\$PWD")" >"$tmp/rtly.args"
echo "\${GH_TOKEN:-}\${GITHUB_TOKEN:-}\${ACTIONS_ID_TOKEN_REQUEST_TOKEN:-}\${ACTIONS_RUNTIME_TOKEN:-}" >"$tmp/tokens"
bazel test //...
[ -z "\${SAYS:-}" ] || echo "\$SAYS" >&2
exit "\${RC:-0}"
EOF
chmod +x "$tmp/bin/"*
export PATH="$tmp/bin:$PATH" HOME="$tmp/home"

fail=0
check() {
  local want=$1 got=$2 label=$3
  if [ "$want" != "$got" ]; then
    echo "FAIL $label: want [$want] got [$got]" >&2
    fail=1
  fi
}
run() {
  : >"$tmp/summary"
  : >"$tmp/bazel.log"
  rc=0
  env RUNNER_TEMP="$tmp/run" GITHUB_STEP_SUMMARY="$tmp/summary" PACKAGE_PATH="$tmp/proj/pkg" \
    GH_TOKEN=a GITHUB_TOKEN=b ACTIONS_ID_TOKEN_REQUEST_TOKEN=c ACTIONS_RUNTIME_TOKEN=d "$@" \
    bash "$here/scripts/test.sh" >"$tmp/out" 2>&1 || rc=$?
}
says() { grep -cF -- "$1" "$tmp/summary" || true; }

run
check 0 $rc passes
check 'test in pkg' "$(cat "$tmp/rtly.args")" runs-in-path
check '' "$(cat "$tmp/tokens")" no-token
check 1 "$(grep -c -- '--disk_cache=' "$tmp/bazel.log")" cached
check 1 "$(says 'passed.')" says-passed
run CACHE=false
check 0 "$(grep -c -- '--disk_cache=' "$tmp/bazel.log" || true)" uncached
run RC=1
check 1 $rc failed
check 1 "$(says 'A test or a proof failed.')" says-failed
run RC=7
check 7 $rc cannot-run
check 1 "$(says 'could not run (exit 7)')" says-cannot-run
check 0 "$(says 'failed')" cannot-run-not-failed
run RC=1 SAYS='ERROR: write failed: No space left on device'
check 1 "$(says 'ran out of disk space')" says-disk
check 0 "$(says 'A test or a proof failed.')" disk-not-failed
run RC=4
check 4 $rc keeps-code
check 1 "$(says 'exit code 4')" says-code

exit $fail
