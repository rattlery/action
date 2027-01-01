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
echo "\${RTLY_DOWNLOAD_COMPILER-}" >"$tmp/allowed"
# The job's secrets and command files, in this process and in the one that started it.
{ env; cat /proc/\$\$/environ /proc/\$PPID/environ 2>/dev/null | tr '\\0' '\\n'; } |
  grep -E 'secret-|^GITHUB_(ENV|PATH|OUTPUT|STEP_SUMMARY)=' >"$tmp/leaked"
bazel test //...
. "$tmp/says"
exit "\$rc"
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
# run [RC=code] [SAYS=line] [NAME=value ...]; the first two go to the fake rtly.
run() {
  : >"$tmp/summary"
  : >"$tmp/bazel.log"
  echo rc=0 >"$tmp/says"
  local pair pass=()
  for pair; do
    case $pair in
      RC=*) echo "rc=${pair#RC=}" >>"$tmp/says" ;;
      SAYS=*) printf 'printf "%%s\\n" %q >&2\n' "${pair#SAYS=}" >>"$tmp/says" ;;
      *) pass+=("$pair") ;;
    esac
  done
  rc=0
  env RUNNER_TEMP="$tmp/run" GITHUB_STEP_SUMMARY="$tmp/summary" PACKAGE_PATH="$tmp/proj/pkg" \
    GITHUB_ENV="$tmp/env" GITHUB_PATH="$tmp/path" GH_TOKEN=secret-a GITHUB_TOKEN=secret-b \
    ACTIONS_RUNTIME_TOKEN=secret-c MY_KEY=secret-d "${pass[@]+"${pass[@]}"}" \
    bash "$here/scripts/test.sh" >"$tmp/out" 2>&1 || rc=$?
}
says() { grep -cF -- "$1" "$tmp/summary" || true; }

run
check 0 $rc passes
check 'test in pkg' "$(cat "$tmp/rtly.args")" runs-in-path
check '' "$(cat "$tmp/leaked")" no-token
check 0 "$(grep -c '::warning::' "$tmp/out" || true)" no-warning
run RTLY_DOWNLOAD_COMPILER=1
check 1 "$(cat "$tmp/allowed")" download-allowed
run ACTIONS_ID_TOKEN_REQUEST_URL=secret-e ACTIONS_ID_TOKEN_REQUEST_TOKEN=secret-f
check 0 $rc warns-only
check 1 "$(grep -c '::warning::This job can ask for an ID token' "$tmp/out")" warning
check '' "$(cat "$tmp/leaked")" no-id-token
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
run RC=1 "SAYS=rtly: the tests did not pass in the package's environment (a setup command failed)."
check 1 "$(says 'A setup command of the package')" says-setup
check 0 "$(says 'A test or a proof failed.')" setup-not-test
run RC=1 "SAYS=rtly: the tests did not pass in the package's environment (some tests did not pass: //:a)."
check 1 "$(says 'A test failed.')" says-test
check 0 "$(says 'was not used')" no-environment-no-note
mkdir -p "$tmp/proj/.devcontainer/rtly"
: >"$tmp/proj/MODULE.bazel"
: >"$tmp/proj/.devcontainer/rtly/devcontainer.json"
run
check 1 "$(says 'was not used')" outside-environment
run "SAYS=Environment from .devcontainer/rtly/devcontainer.json: image postgres:17"
check 0 "$(says 'was not used')" inside-environment
mkdir -p "$tmp/proj/pkg/.devcontainer"
mv "$tmp/proj/.devcontainer/rtly" "$tmp/proj/pkg/.devcontainer/"
run
check 1 "$(says 'not one in a folder below it')" below-the-module
check 0 "$(says 'says why')" below-no-log-claim
run RC=4 "SAYS=::error::from the package"
check 4 $rc keeps-code
token=$(sed -n 's/^::stop-commands:://p' "$tmp/out")
check "stop package resume own" "$(awk -v t="$token" '
  $0 == "::stop-commands::" t { print "stop" }
  $0 == "::error::from the package" { print "package" }
  $0 == "::" t "::" { print "resume" }
  /^::error::rtly test stopped/ { print "own" }' "$tmp/out" | paste -sd' ')" commands-off-around-test
check 1 "$(says 'exit code 4')" says-code

uncached=$(awk '
  function step() { if (s ~ /uses: actions\/cache/ && s !~ /inputs\.cache == .true./) print name; s = ""; name = $0 }
  /^    - / { step() }
  { s = s "\n" $0 }
  END { step() }' "$here/action.yml")
check '' "$uncached" cache-steps-honour-cache-false

exit $fail
