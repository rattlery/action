#!/usr/bin/env bash
set -euo pipefail

meminfo=${MEMINFO:-/proc/meminfo}
[ -r "$meminfo" ] || exit 0
kb=$(awk '$1 == "MemTotal:" { print $2 }' "$meminfo")
[ -n "$kb" ] && [ "$kb" -lt $((12 * 1024 * 1024)) ] || exit 0

# A restored disk cache is keyed on the compiler, and then the standard library is not proved again.
cache=${CACHE:-true}
if [ "${cache,,}" = true ] && [ -n "$(ls -A "$HOME/.cache/rtly-bazel/disk" 2>/dev/null)" ]; then
  exit 0
fi

gb=$(awk -v kb="$kb" 'BEGIN { printf "%.1f", kb / 1048576 }')
text="This machine has $gb GB of memory and proving the standard library needs about 16 GB, so GitHub may cut the job off."
echo "::warning::$text Use a runner with 16 GB, or a public repository."
