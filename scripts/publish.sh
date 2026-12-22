#!/usr/bin/env bash
set -euo pipefail

if [ -z "${ARCHIVE:-}" ]; then
  exec rtly publish --yes "${PACKAGE_PATH:-.}"
fi

for var in ARCHIVE SIGNATURE CLAIMS; do
  if [ -n "${!var:-}" ] && [ ! -e "${!var}" ]; then
    echo "${var,,} file not found: ${!var}" >&2
    exit 1
  fi
done

args=(publish --yes --archive "$ARCHIVE")
if [ -n "${SIGNATURE:-}" ]; then
  args+=(--signature "$SIGNATURE")
fi
if [ -n "${CLAIMS:-}" ]; then
  args+=(--claims "$CLAIMS")
fi
exec rtly "${args[@]}"
