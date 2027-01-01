#!/usr/bin/env bash
code=0
"$GITHUB_WORKSPACE/.rtly-main/rtly.real" "$@" || code=$?
if [ "${1:-}" = claims ] && [[ "$*" != *--help* ]]; then
  if [ "$TRIAL_CASE" = fails ]; then
    printf '::warning::from package text\nthe made-up secret is %s\n' "$TRIAL_SECRET" >&2
  elif [ "$TRIAL_CASE" = nolib ]; then
    find "$GITHUB_WORKSPACE/trial/nolib" -name report.md -delete
  fi
fi
exit "$code"
