#!/usr/bin/env bash
# shellcheck disable=SC2034 # the scripts that source this read title and commit
# The pull request controls rattlery.json: only a well-formed name reaches markup.
id=$(jq -r '.name // empty' "${PACKAGE_PATH:-.}/rattlery.json" 2>/dev/null | tr -d '\r' || true)
if [[ $id =~ ^([a-z0-9._-]+/)+[a-z0-9-]+$ ]]; then
  title="\`$id\`"
else
  id=${PACKAGE_PATH:-.}
  id=${id//[^A-Za-z0-9._\/-]/}
  title="the package in \`$id\`"
fi
commit=${HEAD_SHA:0:7}
