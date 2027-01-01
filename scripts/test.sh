#!/usr/bin/env bash
set -euo pipefail
here=$(dirname "${BASH_SOURCE[0]}")
# The package's tests and setup commands get none of the job's variables that hold or take a secret,
# not even through /proc: the script starts again with only these.
if [ "${1:-}" != --clean ]; then
  if [ -n "${ACTIONS_ID_TOKEN_REQUEST_URL:-}" ]; then
    echo "::warning::This job can ask for an ID token (id-token: write), and the tests run the package's code. Give them a job of their own with contents: read."
  fi
  keep=()
  for name in PATH HOME USER LOGNAME SHELL LANG LC_ALL TERM TMPDIR CI GITHUB_ACTIONS GITHUB_WORKSPACE \
    RUNNER_OS RUNNER_TEMP RUNNER_TOOL_CACHE PACKAGE_PATH CACHE RTLY_DOWNLOAD_COMPILER JAVA_HOME BAZELISK_HOME USE_BAZEL_VERSION \
    DOCKER_HOST DOCKER_CONFIG DOCKER_CONTEXT XDG_RUNTIME_DIR HTTP_PROXY HTTPS_PROXY NO_PROXY \
    http_proxy https_proxy no_proxy; do
    [ -z "${!name+set}" ] || keep+=("$name=${!name}")
  done
  exec env -i "${keep[@]}" bash "$here/test.sh" --clean "$GITHUB_STEP_SUMMARY"
fi
summary=$2
. "$here/cutoff.sh"
. "$here/cached.sh"
. "$here/mute.sh"

cd "${PACKAGE_PATH:-.}"
cached_bazel
log=$RUNNER_TEMP/test.log
rc=0
testing() { rtly test 2>&1 | tee "$log"; }
muted testing || rc=$?

# rtly has one exit code for a failed setup command, test and proof, so its words tell them apart.
said() { grep -qF -- "$1" "$log"; }
case $rc in
  0) text="The tests and proofs passed." ;;
  *)
    why=$(cut_off "$log")
    if [ -n "$why" ]; then
      text="The tests could not run: $(reason "$why"). This says nothing about whether they pass."
    elif [ "$rc" -eq 1 ] && said "in the package's environment (a setup command failed)"; then
      text="A setup command of the package's environment failed, so no test ran. The log of this step says which."
    elif [ "$rc" -eq 1 ] && said "in the package's environment (some tests did not pass"; then
      text="A test failed. The log of this step says which."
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

# rtly reads the environment at the Bazel workspace, and names it before it uses it.
env_file=.devcontainer/rtly/devcontainer.json
root=$PWD
while [ ! -f "$root/MODULE.bazel" ] && [ "$root" != "$(dirname "$root")" ]; do
  root=$(dirname "$root")
done
if ! said "Environment from $env_file: image "; then
  if [ -f "$root/$env_file" ]; then
    text="$text The environment in \`$env_file\` was not used. The log of this step says why."
  elif [ -f "$env_file" ]; then
    text="$text The environment in \`$env_file\` was not used: rtly reads the one next to \`MODULE.bazel\`, not one in a folder below it."
  fi
fi
printf '## Rattle tests\n\n%s\n' "$text" >>"$summary"
exit "$rc"
