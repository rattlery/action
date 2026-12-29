#!/usr/bin/env bash
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/badges.sh"

warn() {
  printf '::warning::%s\n' "${1//[$'\r\n']/ }"
}

skip() {
  warn "$1, so this is published without a folder"
  return 1
}

check_folder() {
  case "$FOLDER" in
    /* | \\* | [A-Za-z]:*) skip "folder must be relative to the workspace, not absolute: $FOLDER" || return ;;
  esac
  [ -e "./$FOLDER" ] || skip "folder not found: $FOLDER" || return
  [ -d "./$FOLDER" ] || skip "folder is a file, not a directory: $FOLDER" || return
  local real
  real=$(cd "./$FOLDER" && pwd -P)
  if [[ "$real/" != "$(pwd -P)/"* ]] || ! git -C "./$FOLDER" rev-parse --show-toplevel >/dev/null 2>&1; then
    skip "folder is not inside the checked-out repository: $FOLDER" || return
  fi
  if [[ "$(rtly publish --help 2>&1 || true)" != *--folder* ]]; then
    skip "folder needs rtly 0.20.0 or newer" || return
  fi
}

compare_names() {
  [ -f "./$FOLDER/rattlery.json" ] || return 0
  local here there
  here=$(jq -r '.name // empty' "./$FOLDER/rattlery.json" 2>/dev/null | tr -d '\r') || return 0
  there=$(tar -xzOf - rattlery.json <"$ARCHIVE" 2>/dev/null | jq -r '.name // empty' 2>/dev/null | tr -d '\r') || return 0
  if [ -n "$here" ] && [ -n "$there" ] && [ "${here,,}" != "${there,,}" ]; then
    warn "folder $FOLDER holds $here, but the archive publishes $there"
  fi
}

if [ -z "${ARCHIVE:-}" ]; then
  if [ -n "${FOLDER:-}" ]; then
    warn "folder is only used with archive, so it is not used here"
  fi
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
  if [ -n "${FOLDER:-}" ] && check_folder; then
    compare_names
    args+=(--folder "$FOLDER")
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
