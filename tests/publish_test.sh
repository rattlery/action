#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin"
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*"\n' > "$tmp/bin/rtly"
chmod +x "$tmp/bin/rtly"
export PATH="$tmp/bin:$PATH"
touch "$tmp/a.tgz" "$tmp/a.sig" "$tmp/a.claims"

fail=0
check() {
  local want=$1 got=$2 label=$3
  if [ "$want" != "$got" ]; then
    echo "FAIL $label: want [$want] got [$got]" >&2
    fail=1
  fi
}
run() { env -i PATH="$PATH" "$@" bash "$here/scripts/publish.sh" 2>&1 || true; }

check "publish --yes ." "$(run PACKAGE_PATH=.)" default-dot
check "publish --yes pkg dir" "$(run "PACKAGE_PATH=pkg dir")" default-path
check "publish --yes --archive $tmp/a.tgz --signature $tmp/a.sig" \
  "$(run "ARCHIVE=$tmp/a.tgz" "SIGNATURE=$tmp/a.sig")" archive
check "publish --yes --archive $tmp/a.tgz --signature $tmp/a.sig --claims $tmp/a.claims" \
  "$(run "ARCHIVE=$tmp/a.tgz" "SIGNATURE=$tmp/a.sig" "CLAIMS=$tmp/a.claims")" archive-claims
touch "$tmp/a b;id.tgz"
check "publish --yes --archive $tmp/a b;id.tgz --signature $tmp/a.sig" \
  "$(run "ARCHIVE=$tmp/a b;id.tgz" "SIGNATURE=$tmp/a.sig")" no-injection
check "publish --yes --archive $tmp/a.tgz" "$(run "ARCHIVE=$tmp/a.tgz")" unsigned-archive
check "publish --yes --archive $tmp/a.tgz --claims $tmp/a.claims" \
  "$(run "ARCHIVE=$tmp/a.tgz" "CLAIMS=$tmp/a.claims")" unsigned-archive-claims
check "archive file not found: $tmp/none" \
  "$(run "ARCHIVE=$tmp/none" "SIGNATURE=$tmp/a.sig")" missing-archive
check "signature file not found: $tmp/none" \
  "$(run "ARCHIVE=$tmp/a.tgz" "SIGNATURE=$tmp/none")" missing-sig-file
check "claims file not found: $tmp/none" \
  "$(run "ARCHIVE=$tmp/a.tgz" "SIGNATURE=$tmp/a.sig" "CLAIMS=$tmp/none")" missing-claims-file

cat > "$tmp/bin/rtly" <<'EOF'
#!/usr/bin/env bash
[ -z "${BROKEN:-}" ] || exit 1
printf 'Published %s 0.1.0\nlog entry 7\n' "${NAME:-github.com/acme/widgets}"
# rtly 0.14 and later
[ -z "${OWN:-}" ] || printf '## Published by rtly\n' >>"$GITHUB_STEP_SUMMARY"
EOF
summary() {
  : >"$tmp/summary"
  run "GITHUB_STEP_SUMMARY=$tmp/summary" "$@" >/dev/null
  grep . "$tmp/summary" | paste -sd'|'
}
badge=https://rattlery.dev/badge/github.com/acme/widgets
page=https://rattlery.dev/packages/github.com/acme/widgets
check "## Rattlery publish|\`\`\`text|Published github.com/acme/widgets 0.1.0|log entry 7|\`\`\`|Badges for your README:|\`\`\`markdown|[![Rattlery]($badge/tier.svg)]($page) [![Re-checked]($badge/rechecked.svg)]($page)|\`\`\`" \
  "$(summary)" summary
check 1 "$(summary NAME=acme/widgets | grep -cF '](https://rattlery.dev/packages/acme/widgets)')" short-name-badge
check "## Rattlery publish|Publishing failed. The log of this step says why." "$(summary BROKEN=1)" failure-summary
check "## Published by rtly" "$(summary OWN=1)" rtly-summary-only

exit $fail
