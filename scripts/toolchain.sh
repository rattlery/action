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
args=(--json)
if [ "${TOOLCHAIN:-false}" = true ]; then
  if [[ $(rtly toolchain install --help 2>/dev/null || true) != *--bazelrc* ]]; then
    echo "toolchain: true needs rtly 0.18.0 or newer: set the version input to v0.18.0 or later" >&2
    exit 1
  fi
  # Bazel refuses the override in a project with no rattle module, so the project's own file comes first.
  reads='^[[:space:]]*(try-)?import[[:space:]]+["'\'']?%workspace%/(\./)?user\.bazelrc["'\'']?([[:space:]]|$)'
  if module=$(above MODULE.bazel) && grep -qsE "$reads" "${module%/*}/.bazelrc"; then
    rc=${module%/*}/user.bazelrc
  else
    rc=$HOME/.bazelrc
    echo "No user.bazelrc is read by the project's .bazelrc, so ~/.bazelrc is used, for every bazel project in this job."
  fi
  touch "$rc"
  sed -i '/ # rattlery-action$/d' "$rc"
  if [ "${CACHE:-true}" = true ]; then
    [ -z "$(tail -c 1 "$rc")" ] || echo >>"$rc"
    # A cache set here makes rtly leave out its own, so only the folders this action uploads are used.
    printf 'common %s # rattlery-action\n' "--disk_cache=$HOME/.cache/rtly-bazel/disk" \
      "--repository_cache=$HOME/.cache/rtly-bazel/repos" >>"$rc"
  fi
  args+=(--bazelrc "$rc")
fi
out=$(rtly toolchain install "${args[@]}" | tail -n 1)
dir=$(jq -er .dir <<<"$out")
workspace=$(jq -r '.workspace // ""' <<<"$out")
if [ -n "$workspace" ]; then
  chmod u+w "$workspace"
  mkdir -p "$workspace/build"
  cp "$dir/bin/rattle" "$workspace/build/rattle"
fi
jq -er .bin <<<"$out" >>"$GITHUB_PATH"

version=$(above .bazelversion) || version=$workspace/.bazelversion
bazel=default
if [ -f "$version" ]; then
  bazel=$(tr -cd '0-9A-Za-z._-' <"$version")
  # Later steps run bazel outside the toolchain's workspace.
  if [ "${TOOLCHAIN:-false}" = true ] && [ "$version" = "$workspace/.bazelversion" ] && [ -z "${USE_BAZEL_VERSION:-}" ]; then
    echo "USE_BAZEL_VERSION=$bazel" >>"$GITHUB_ENV"
  fi
fi
lock=none
if file=$(above rtly.lock); then
  lock=$(sha256sum "$file" | cut -c1-16)
fi
prefix="rtly-bazel-${RUNNER_OS_NAME:-Linux}-$(basename "$dir")-$bazel-"
{
  echo "workspace=$workspace"
  echo "restore-key=$prefix"
  echo "cache-key=$prefix$lock"
} >>"$GITHUB_OUTPUT"
