#!/usr/bin/env bash
set -euo pipefail

cd "${PACKAGE_PATH:-.}"
out=$(rtly toolchain install --json | tail -n 1)
dir=$(jq -er .dir <<<"$out")
workspace=$(jq -r '.workspace // ""' <<<"$out")
if [ -n "$workspace" ]; then
  chmod u+w "$workspace"
  mkdir -p "$workspace/build"
  cp "$dir/bin/rattle" "$workspace/build/rattle"
fi
jq -er .bin <<<"$out" >>"$GITHUB_PATH"

above() {
  local at=$PWD
  while [ ! -f "$at/$1" ] && [ "$at" != "$(dirname "$at")" ]; do
    at=$(dirname "$at")
  done
  [ -f "$at/$1" ] && echo "$at/$1"
}
version=$(above .bazelversion) || version=$workspace/.bazelversion
bazel=default
if [ -f "$version" ]; then
  bazel=$(tr -cd '0-9A-Za-z._-' <"$version")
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
