#!/usr/bin/env bash
set -euo pipefail
here=$(dirname "${BASH_SOURCE[0]}")
. "$here/cutoff.sh"
. "$here/cached.sh"
# The package's tests and setup commands get no token of the job.
unset GH_TOKEN GITHUB_TOKEN ACTIONS_ID_TOKEN_REQUEST_TOKEN ACTIONS_ID_TOKEN_REQUEST_URL ACTIONS_RUNTIME_TOKEN

cd "${PACKAGE_PATH:-.}"
cached_bazel
log=$RUNNER_TEMP/test.log
rc=0
rtly test 2>&1 | tee "$log" || rc=$?

why=
case $rc in
  0) text="The tests and proofs passed." ;;
  *)
    why=$(cut_off "$log")
    if [ -n "$why" ]; then
      text="The tests could not run: $(reason "$why"). This says nothing about whether they pass."
    elif [ "$rc" -eq 1 ]; then
      text="A test or a proof failed. The log of this step says which."
    elif [ "$rc" -eq 7 ]; then
      text="The tests could not run (exit 7). This says nothing about whether they pass. The log of this step says why."
    else
      text="rtly test stopped with exit code $rc. The log of this step says why."
    fi
    echo "::error::$text"
    ;;
esac
printf '## Rattle tests\n\n%s\n' "$text" >>"$GITHUB_STEP_SUMMARY"
exit "$rc"
