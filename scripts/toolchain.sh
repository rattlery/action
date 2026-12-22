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
{
  echo "id=$(basename "$dir")"
  echo "workspace=$workspace"
} >>"$GITHUB_OUTPUT"
