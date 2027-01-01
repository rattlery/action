#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin"
cat > "$tmp/bin/rtly" <<'EOF'
#!/usr/bin/env bash
if [ "$*" = "publish --help" ]; then
  [ -n "${OLD:-}" ] || echo "  --folder <dir>"
  exit 0
fi
printf '%s\n' "$*"
EOF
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
repo="$tmp/repo"
mkdir -p "$repo/seeds/hex" "$repo/a b;id" "$tmp/outside" "$tmp/plain/pkg"
git init -q "$repo"
touch "$repo/file"
printf '{"name":"github.com/acme/hex"}' >"$repo/seeds/hex/rattlery.json"
printf '{"name":"github.com/Acme/Hex"}' >"$tmp/rattlery.json"
tar -C "$tmp" -czf "$tmp/same.tgz" rattlery.json
printf '{"name":"github.com/acme/other"}' >"$tmp/rattlery.json"
tar -C "$tmp" -czf "$tmp/other.tgz" rattlery.json
in_repo() { (cd "$repo" && run "$@"); }
folder() { in_repo "ARCHIVE=$tmp/a.tgz" "FOLDER=$1"; }

check "publish --yes --archive $tmp/a.tgz --folder seeds/hex" "$(folder seeds/hex)" archive-folder
check "publish --yes --archive $tmp/a.tgz --folder a b;id" "$(folder "a b;id")" folder-no-injection
check "publish --yes --archive $tmp/a.tgz" "$(folder "")" empty-folder
check "publish --yes --archive $tmp/same.tgz --folder seeds/hex" \
  "$(in_repo "ARCHIVE=$tmp/same.tgz" FOLDER=seeds/hex)" same-name
check "::warning::folder seeds/hex holds github.com/acme/hex, but the archive publishes github.com/acme/other
publish --yes --archive $tmp/other.tgz --folder seeds/hex" \
  "$(in_repo "ARCHIVE=$tmp/other.tgz" FOLDER=seeds/hex)" other-name
check "::warning::folder is only used with archive, so it is not used here
publish --yes pkg" "$(in_repo PACKAGE_PATH=pkg FOLDER=nowhere)" folder-without-archive
skipped() { printf '::warning::%s, so this is published without a folder\npublish --yes --archive %s' "$1" "$tmp/a.tgz"; }
check "$(skipped "folder not found: nowhere")" "$(folder nowhere)" missing-folder
check "$(skipped "folder is a file, not a directory: file")" "$(folder file)" file-folder
check "$(skipped "folder must be relative to the workspace, not absolute: $repo/seeds")" \
  "$(folder "$repo/seeds")" absolute-folder
check "$(skipped "folder is not inside the checked-out repository: ../outside")" \
  "$(folder ../outside)" leaving-folder
check "$(skipped "folder is not inside the checked-out repository: pkg")" \
  "$(cd "$tmp/plain" && run "ARCHIVE=$tmp/a.tgz" FOLDER=pkg)" folder-without-git
check "$(skipped "folder needs rtly 0.20.0 or newer")" \
  "$(in_repo "ARCHIVE=$tmp/a.tgz" FOLDER=seeds/hex OLD=1)" old-rtly
check "publish --yes --archive $tmp/a.tgz" "$(in_repo "ARCHIVE=$tmp/a.tgz" OLD=1)" old-rtly-no-folder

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

default=$(awk '/^  version:/ { inside = 1 } inside && $1 == "default:" { print $2; exit }' "$here/action.yml")
check 1 "$(grep -cF "inputs.version || '$default'" "$here/action.yml")" empty-version-default

exit $fail
