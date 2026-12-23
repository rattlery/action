# shellcheck shell=bash
badges() {
  local page="https://rattlery.dev/packages/$1" badge="https://rattlery.dev/badge/$1"
  printf '```markdown\n'
  printf '[![Rattlery](%s/tier.svg)](%s) [![Re-checked](%s/rechecked.svg)](%s)\n' "$badge" "$page" "$badge" "$page"
  printf '```\n'
}
