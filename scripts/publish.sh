#!/usr/bin/env bash
set -euo pipefail

if [ -z "${ARCHIVE:-}" ]; then
  exec rtly publish --yes "${PACKAGE_PATH:-.}"
fi

for var in NAME VERSION SIGNATURE; do
  if [ -z "${!var:-}" ]; then
    echo "archive needs the name, version and signature inputs: ${var,,} is empty" >&2
    exit 1
  fi
done
for var in ARCHIVE SIGNATURE CLAIMS; do
  if [ -n "${!var:-}" ] && [ ! -e "${!var}" ]; then
    echo "${var,,} file not found: ${!var}" >&2
    exit 1
  fi
done

args=(publish --yes --archive "$ARCHIVE" --name "$NAME" --version "$VERSION" --signature "$SIGNATURE")
if [ -n "${CLAIMS:-}" ]; then
  args+=(--claims "$CLAIMS")
fi
exec rtly "${args[@]}"
