#!/usr/bin/env bash
set -euo pipefail

if [ -z "${ARCHIVE:-}" ]; then
  exec rtly publish --yes "${PACKAGE_PATH:-.}"
fi

if [ -z "${SIGNATURE:-}" ]; then
  echo "archive needs the signature input" >&2
  exit 1
fi
for var in ARCHIVE SIGNATURE CLAIMS; do
  if [ -n "${!var:-}" ] && [ ! -e "${!var}" ]; then
    echo "${var,,} file not found: ${!var}" >&2
    exit 1
  fi
done

args=(publish --yes --archive "$ARCHIVE" --signature "$SIGNATURE")
if [ -n "${CLAIMS:-}" ]; then
  args+=(--claims "$CLAIMS")
fi
exec rtly "${args[@]}"
