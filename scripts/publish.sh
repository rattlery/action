#!/usr/bin/env bash
set -euo pipefail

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

name=$(sed -nE 's#^(Published )?([a-z0-9-]+/[a-z0-9-]+) [0-9].*#\2#p' "$log" | head -n 1)
{
  printf '## Rattlery publish\n\n```text\n'
  cat "$log"
  printf '```\n'
  if [ -n "$name" ]; then
    page="https://rattlery.dev/packages/$name"
    badge="https://rattlery.dev/badge/$name"
    printf '\nBadges for your README:\n\n```markdown\n'
    printf '[![Rattlery](%s/tier.svg)](%s) [![Re-checked](%s/rechecked.svg)](%s)\n' "$badge" "$page" "$badge" "$page"
    printf '```\n'
  fi
} >>"$summary"
