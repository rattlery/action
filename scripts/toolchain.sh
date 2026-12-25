#!/usr/bin/env bash
set -euo pipefail

cd "${PACKAGE_PATH:-.}"
above() {
  local at=$PWD
  while [ ! -f "$at/$1" ] && [ "$at" != "$(dirname "$at")" ]; do
    at=$(dirname "$at")
  done
  [ -f "$at/$1" ] && echo "$at/$1"
}
# GitHub compares the inputs without case.
toolchain=${TOOLCHAIN:-false}
toolchain=${toolchain,,}
cache=${CACHE:-true}
args=(--json)
pin=
if [ "$toolchain" = true ]; then
  if [[ $(rtly toolchain install --help 2>/dev/null || true) != *--bazelrc* ]]; then
    echo "toolchain: true needs rtly 0.16.0 or newer: set the version input to v0.16.0 or later" >&2
    exit 1
  fi
  if ! command -v bazel >/dev/null; then
    echo "toolchain: true needs bazel on PATH: install it in a step before this action" >&2
    exit 1
  fi
  # Bazelisk puts this variable and .bazeliskrc above .bazelversion.
  pin=${USE_BAZEL_VERSION:-}
  for file in "$(above .bazeliskrc || true)" "$HOME/.bazeliskrc"; do
    if [ -z "$pin" ] && [ -f "$file" ]; then
      pin=$(sed -n 's/^[[:space:]]*USE_BAZEL_VERSION[[:space:]]*=//p' "$file" | head -n 1 | tr -cd '0-9A-Za-z._-')
    fi
  done
  # The runner empties RUNNER_TEMP after the job, so nothing here reaches a later one.
  shim=$(mktemp -d "$RUNNER_TEMP/rattle-bazel.XXXXXX")
  rc=$shim/rattle.bazelrc
  if [ "${cache,,}" = true ]; then
    # A cache set here makes rtly leave out its own, so only the folders this action uploads are used.
    printf 'common %s # rattlery-action\n' "--disk_cache=$HOME/.cache/rtly-bazel/disk" \
      "--repository_cache=$HOME/.cache/rtly-bazel/repos" >"$rc"
  else
    # An empty disk cache stops rtly adding a lasting one.
    echo 'common --disk_cache= # rattlery-action' >"$rc"
  fi
  args+=(--bazelrc "$rc")
fi
out=$(rtly toolchain install "${args[@]}")
dir=$(jq -er .dir <<<"$out")
workspace=$(jq -r '.workspace // ""' <<<"$out")
if [ -n "$workspace" ]; then
  chmod u+w "$workspace"
  mkdir -p "$workspace/build"
  cp "$dir/bin/rattle" "$workspace/build/rattle"
fi
jq -er .bin <<<"$out" >>"$GITHUB_PATH"
if [ "$toolchain" = true ]; then
  for name in bazel bazelisk; do
    real=$(command -v "$name") || continue
    # Bazel takes --version, and Bazelisk its own flags, only as the first argument.
    printf '#!/usr/bin/env bash\n[ "${1:-}" != --version ] || exec %q --version\ncase ${1:-} in --strict | --migrate | --bisect=*) exec %q "$1" --bazelrc=%q "${@:2}" ;; esac\nexec %q --bazelrc=%q "$@"\n' \
      "$real" "$real" "$rc" "$real" "$rc" >"$shim/$name"
    chmod +x "$shim/$name"
  done
  echo "$shim" >>"$GITHUB_PATH"
  echo "Do not add the try-import line above to .bazelrc: bazel in later steps of this job already reads that file."
fi

version=$(above .bazelversion) || version=$workspace/.bazelversion
bazel=default
if [ -n "$pin" ]; then
  bazel=$pin
elif [ -f "$version" ]; then
  bazel=$(tr -cd '0-9A-Za-z._-' <"$version")
  # Later steps run bazel outside the toolchain's workspace.
  if [ "$toolchain" = true ] && [ "$version" = "$workspace/.bazelversion" ]; then
    echo "USE_BAZEL_VERSION=$bazel" >>"$GITHUB_ENV"
  fi
fi
# Without a lock the week is the key, since GitHub never overwrites a saved entry.
lock=none-$(date -u +%G%V)
if file=$(above rtly.lock); then
  lock=$(sha256sum "$file" | cut -c1-16)
fi
prefix="rtly-bazel-${RUNNER_OS_NAME:-Linux}-$(basename "$dir")-$bazel-"
{
  echo "workspace=$workspace"
  echo "restore-key=$prefix"
  echo "cache-key=$prefix$lock"
} >>"$GITHUB_OUTPUT"
