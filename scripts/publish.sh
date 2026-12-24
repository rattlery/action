#!/usr/bin/env bash
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/badges.sh"

if [ -z "${ARCHIVE:-}" ]; then
  args=(publish --yes "${PACKAGE_PATH:-.}")
else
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
fi

summary=${GITHUB_STEP_SUMMARY:-/dev/null}
log=$(mktemp)
trap 'rm -f "$log"' EXIT
if ! rtly "${args[@]}" | tee "$log"; then
  printf '## Rattlery publish\n\nPublishing failed. The log of this step says why.\n' >>"$summary"
  exit 1
fi

# rtly 0.14 and later writes its own job summary.
if [ -s "$summary" ]; then
  exit 0
fi

name=$(sed -nE 's#^(Published )?(([a-z0-9._-]+/)+[a-z0-9-]+) [0-9].*#\2#p' "$log" | head -n 1)
{
  printf '## Rattlery publish\n\n```text\n'
  cat "$log"
  printf '```\n'
  if [ -n "$name" ]; then
    printf '\nBadges for your README:\n\n'
    badges "$name"
  fi
} >>"$summary"
