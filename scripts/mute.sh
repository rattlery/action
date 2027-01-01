#!/usr/bin/env bash
# The runner obeys "::" lines in the log, so it is told to ignore them while package text is printed.
# The markers and that text share one pipe, so the runner reads them in order.
exec 2>&1

muted() {
  local token code=0
  token=$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')
  echo "::stop-commands::$token" >&2
  "$@" || code=$?
  # The newline ends a last line the package left open.
  printf '\n::%s::\n' "$token" >&2
  return "$code"
}
