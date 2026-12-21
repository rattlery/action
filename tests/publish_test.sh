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
check "publish --yes --archive $tmp/a.tgz --name n --version 1.0.0 --signature $tmp/a.sig" \
  "$(run "ARCHIVE=$tmp/a.tgz" NAME=n VERSION=1.0.0 "SIGNATURE=$tmp/a.sig")" archive
check "publish --yes --archive $tmp/a.tgz --name n --version 1.0.0 --signature $tmp/a.sig --claims $tmp/a.claims" \
  "$(run "ARCHIVE=$tmp/a.tgz" NAME=n VERSION=1.0.0 "SIGNATURE=$tmp/a.sig" "CLAIMS=$tmp/a.claims")" archive-claims
check "publish --yes --archive $tmp/a.tgz --name n; id --version 1.0.0 --signature $tmp/a.sig" \
  "$(run "ARCHIVE=$tmp/a.tgz" "NAME=n; id" VERSION=1.0.0 "SIGNATURE=$tmp/a.sig")" no-injection
check "archive needs the name, version and signature inputs: name is empty" \
  "$(run "ARCHIVE=$tmp/a.tgz" VERSION=1 "SIGNATURE=$tmp/a.sig")" missing-name
check "archive needs the name, version and signature inputs: version is empty" \
  "$(run "ARCHIVE=$tmp/a.tgz" NAME=n "SIGNATURE=$tmp/a.sig")" missing-version
check "archive needs the name, version and signature inputs: signature is empty" \
  "$(run "ARCHIVE=$tmp/a.tgz" NAME=n VERSION=1)" missing-signature
check "archive file not found: $tmp/none" \
  "$(run "ARCHIVE=$tmp/none" NAME=n VERSION=1 "SIGNATURE=$tmp/a.sig")" missing-archive
check "signature file not found: $tmp/none" \
  "$(run "ARCHIVE=$tmp/a.tgz" NAME=n VERSION=1 "SIGNATURE=$tmp/none")" missing-sig-file
check "claims file not found: $tmp/none" \
  "$(run "ARCHIVE=$tmp/a.tgz" NAME=n VERSION=1 "SIGNATURE=$tmp/a.sig" "CLAIMS=$tmp/none")" missing-claims-file

exit $fail
