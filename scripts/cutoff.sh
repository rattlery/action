#!/usr/bin/env bash
# What ended a run for want of room or network, which says nothing about the proofs.
# Only Bazel's, Java's and Rattle's own error lines count: quoted code and test output never do.
cut_off() {
  local own errors lines free
  own=$(awk '/^=+ Test output for / { test = 1 }
    !test { sub(/^exit status [0-9]+: /, ""); print }
    /^=+\r?$/ { test = 0 }' "$1" | tr -d '\r')
  errors=$(grep -E '^error(\[[A-Za-z0-9_]+\])?: ' <<<"$own" || true)
  # A Rattle error is a proof error, unless the system refused it a write or memory.
  if [ -n "$errors" ] &&
    grep -vE '(No space left on device|Disk quota exceeded|Cannot allocate memory) \(os error [0-9]+\)$' <<<"$errors" >/dev/null; then
    return 0
  fi
  lines=$(grep -E '^((ERROR|FATAL|error(\[[A-Za-z0-9_]+\])?): |Error in [a-z_]+: |(Caused by: )?java\.|Exception in thread |Server terminated abruptly)' <<<"$own" || true)
  free=$(df -Pk "$HOME" | awk 'NR == 2 { print $4 }')
  if [ "${free:-0}" -lt $((1024 * 1024)) ] || grep -E 'No space left on device|Disk quota exceeded' <<<"$lines" >/dev/null; then
    echo disk
  elif grep -E 'OutOfMemoryError|Cannot allocate memory|^Server terminated abruptly| failed: \((Killed|Exit 137)\)' <<<"$lines" >/dev/null; then
    echo memory
  elif grep -E 'Error downloading|UnknownHostException|Unknown host|Could not resolve host|Temporary failure in name resolution|Network is unreachable|Connection (reset|refused|timed out)|(connect|Read) timed out|GET returned 5[0-9][0-9]' <<<"$lines" >/dev/null; then
    echo network
  fi
}

reason() {
  case $1 in
    disk) echo "the runner ran out of disk space" ;;
    memory) echo "the runner ran out of memory" ;;
    network) echo "a download failed" ;;
  esac
}
