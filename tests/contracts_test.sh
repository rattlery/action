#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/run" "$tmp/repo/pkg"

# jq writes CRLF on Windows.
printf '#!/usr/bin/env bash\n"%s" "$@" | tr -d "\\r"\n' "$(command -v jq)" >"$tmp/bin/jq"
cat >"$tmp/bin/rtly" <<'EOF'
#!/usr/bin/env bash
case "$1 $2" in
  "claims "*) [ -z "${BROKEN:-}" ] || exit 1; echo '{"properties":[]}' ;;
  "list --json")
    printf '{"packages":[{"name":"github.com/a/dep","version":"%s"},{"name":"--x","version":"%s"}]}\n' \
      "$(cat version)" "$(cat version)" ;;
  "diff --claims")
    [ -z "${OLD:-}" ] || exit 2
    echo '{"changes":[{"text":"a: says changed <b> @x </pre>","weaker":true},{"text":"b: proved before, now missing","weaker":true},{"text":"c: assumed before, now proved","weaker":false},{"text":"new property d: proved","weaker":false}]}' ;;
  "diff github.com/a/dep") echo '{"changes":[{"text":"e: proved before, now assumed","weaker":true},{"text":"new property f: proved","weaker":false}]}' ;;
  *) exit 2 ;;
esac
EOF
cat >"$tmp/bin/gh" <<EOF
#!/usr/bin/env bash
[ -z "\${DENIED:-}" ] || exit 1
case "\$*" in
  *--paginate*) cat "$tmp/comments" ;;
  *) echo "\$*" >>"$tmp/gh.log"; cat >"$tmp/body" ;;
esac
EOF
chmod +x "$tmp/bin/"*
export PATH="$tmp/bin:$PATH"

git() { command git -C "$tmp/repo" -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false "$@"; }
git init -q
echo 1.0.0 >"$tmp/repo/pkg/version"
git add -A
git commit -qm base
base=$(git rev-parse HEAD)
echo 1.1.0 >"$tmp/repo/pkg/version"

fail=0
check() {
  local want=$1 got=$2 label=$3
  if [ "$want" != "$got" ]; then
    echo "FAIL $label: want [$want] got [$got]" >&2
    fail=1
  fi
}
compare() {
  : >"$tmp/run/summary"
  echo '{"properties":[]}' >"$tmp/run/claims.json"
  env RUNNER_TEMP="$tmp/run" GITHUB_STEP_SUMMARY="$tmp/run/summary" PACKAGE_PATH="$tmp/repo/pkg" \
    BASE_SHA="$base" "$@" bash "$here/scripts/contracts.sh" >"$tmp/run/out" 2>&1
}
says() { grep -cF -- "$1" "$tmp/run/summary" || true; }

compare
check 0 $? compares
check 'Weaker|Gone|Stronger or no weaker|New|Weaker' \
  "$(grep -E '^(Weaker|Gone|Stronger|New)' "$tmp/run/summary" | paste -sd'|')" kinds
check 1 "$(says '&lt;b&gt; @x &lt;/pre&gt;')" escaped
check 1 "$(says 'github.com/a/dep 1.0.0 to 1.1.0')" dependency
check 0 "$(says 'new property f')" dependency-new-left-out
check 0 "$(says -- '--x')" bad-name-skipped

comment() {
  : >"$tmp/gh.log"
  [ -n "${NONE:-}" ] || echo report >"$tmp/run/contracts.md"
  env RUNNER_TEMP="$tmp/run" PACKAGE_PATH=. REPO=o/r HEAD_REPO=o/r PR=7 "$@" bash "$here/scripts/comment.sh" >"$tmp/run/out" 2>&1
}
echo '[]' >"$tmp/comments"
comment
check 0 $? comments
check 'api repos/o/r/issues/7/comments --input - --silent' "$(cat "$tmp/gh.log")" created
check 1 "$(grep -c 'rattlery-contracts \.' "$tmp/body")" marker
echo '[{"id":5,"user":{"login":"github-actions[bot]"},"body":"<!-- rattlery-contracts . -->\nold"}]' >"$tmp/comments"
comment
check 'api -X PATCH repos/o/r/issues/comments/5 --input - --silent' "$(cat "$tmp/gh.log")" updated
head -c 200000 /dev/zero | tr '\0' a >"$tmp/run/contracts.md"
NONE=1 comment
check 1 "$(jq '.body | length < 65536' "$tmp/body" | grep -c true)" not-huge
comment HEAD_REPO=fork/r
check '' "$(cat "$tmp/gh.log")" fork
comment DENIED=1
check 0 $? denied
check 1 "$(grep -c 'pull-requests: write' "$tmp/run/out")" denied-says
NONE=1 comment RUN_URL=https://example.com/run/1
check 'api -X PATCH repos/o/r/issues/comments/5 --input - --silent' "$(cat "$tmp/gh.log")" stale-updated
check '<!-- rattlery-contracts . -->|The contracts of the newest commit could not be compared: https://example.com/run/1' \
  "$(jq -r .body "$tmp/body" | tr -d '\r' | paste -sd'|')" stale-line
NONE=1 comment RUN_URL=u HEAD_REPO=fork/r
check '' "$(cat "$tmp/gh.log")" stale-fork
echo '[]' >"$tmp/comments"
NONE=1 comment RUN_URL=u
check '' "$(cat "$tmp/gh.log")" no-comment-made

compare OLD=1
check 1 "$(says 'needs rtly 0.14 or newer')" old-rtly
check 1 "$(says 'github.com/a/dep 1.0.0')" old-rtly-dependency
compare BROKEN=1
check 1 "$(says 'the base branch does not build')" base-broken
compare BASE_SHA=0000000000000000000000000000000000000000
check 0 $? never-fails
check 1 "$(grep -c '::warning::' "$tmp/run/out")" warns

exit $fail
