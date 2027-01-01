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
[[ $1 != diff || -z ${GATED:-} ]] || trap 'exit 8' EXIT
case "$1 $2" in
  "claims "*) [ -z "${BROKEN:-}" ] || exit 1; echo '{"properties":[]}' ;;
  "list --json")
    printf '{"packages":[{"name":"github.com/a/dep","version":"%s"},{"name":"--x","version":"%s"}]}\n' \
      "$(cat version)" "$(cat version)" ;;
  "diff --claims")
    [ -z "${OLD:-}" ] || exit 2
    echo '{"changes":[{"text":"a: says changed <b> @x </pre>","weaker":true},{"text":"b: proved before, now missing","weaker":true},{"text":"c: assumed before, now proved","weaker":false},{"text":"new property d: proved","weaker":false},{"text":"g: statement changed, check it is not weaker\n      before: x\n      now:    y","weaker":true}]}' ;;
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
echo '{"name":"github.com/a/pkg"}' >"$tmp/repo/pkg/rattlery.json"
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
    BASE_SHA="$base" HEAD_SHA=abcdef0123456789 "$@" bash "$here/scripts/contracts.sh" >"$tmp/run/out" 2>&1
}
says() { grep -cF -- "$1" "$tmp/run/summary" || true; }

compare
check 0 $? compares
check 'Weaker|Gone|Changed, please check|Stronger or no weaker|New|Weaker' \
  "$(grep -E '^(Weaker|Gone|Changed|Stronger|New)' "$tmp/run/summary" | paste -sd'|')" kinds
check 1 "$(says '&lt;b&gt; @x &lt;/pre&gt;')" escaped
check 1 "$(says '## Contract changes in `github.com/a/pkg` at abcdef0, against the base branch')" heading
check 1 "$(says 'github.com/a/dep 1.0.0 to 1.1.0')" dependency
check 0 "$(says 'new property f')" dependency-new-left-out
check 0 "$(says -- '--x')" bad-name-skipped

comment() {
  : >"$tmp/gh.log"
  [ -n "${NONE:-}" ] || echo report >"$tmp/run/contracts.md"
  env RUNNER_TEMP="$tmp/run" PACKAGE_PATH="$tmp/repo/pkg" HEAD_SHA=abcdef0123456789 REPO=o/r HEAD_REPO=o/r PR=7 "$@" bash "$here/scripts/comment.sh" >"$tmp/run/out" 2>&1
}
echo '[]' >"$tmp/comments"
comment
check 0 $? comments
check 'api repos/o/r/issues/7/comments --input - --silent' "$(cat "$tmp/gh.log")" created
check 1 "$(grep -c 'rattlery-contracts github.com/a/pkg -->' "$tmp/body")" marker
echo '[{"id":5,"user":{"login":"github-actions[bot]"},"body":"<!-- rattlery-contracts github.com/a/pkg -->\nold"}]' >"$tmp/comments"
comment
check 'api -X PATCH repos/o/r/issues/comments/5 --input - --silent' "$(cat "$tmp/gh.log")" updated
head -c 200000 /dev/zero | tr '\0' a >"$tmp/run/contracts.md"
NONE=1 comment
check 1 "$(jq '.body | length < 65536' "$tmp/body" | grep -c true)" not-huge
comment HEAD_REPO=fork/r
check '' "$(cat "$tmp/gh.log")" fork
comment DENIED=1
check 0 $? denied
check 1 "$(grep -c 'pull-requests: write. An older comment may be out of date' "$tmp/run/out")" denied-says
mkdir "$tmp/other"
echo '{"name":"github.com/a/other"}' >"$tmp/other/rattlery.json"
comment PACKAGE_PATH="$tmp/other"
check 'api repos/o/r/issues/7/comments --input - --silent' "$(cat "$tmp/gh.log")" own-comment-per-package
echo '{"name":"x -->@y"}' >"$tmp/other/rattlery.json"
comment PACKAGE_PATH="$tmp/other"
check 0 "$(grep -c '@y' "$tmp/body")" bad-package-name
NONE=1 comment RUN_URL=https://example.com/run/1
check 'api -X PATCH repos/o/r/issues/comments/5 --input - --silent' "$(cat "$tmp/gh.log")" stale-updated
check '<!-- rattlery-contracts github.com/a/pkg -->|The contracts of `github.com/a/pkg` at abcdef0 could not be compared: https://example.com/run/1' \
  "$(jq -r .body "$tmp/body" | tr -d '\r' | paste -sd'|')" stale-line
NONE=1 comment RUN_URL=u HEAD_REPO=fork/r
check '' "$(cat "$tmp/gh.log")" stale-fork
echo '[]' >"$tmp/comments"
NONE=1 comment RUN_URL=u
check '' "$(cat "$tmp/gh.log")" no-comment-made

rc=0
compare GATED=1 || rc=$?
check 8 $rc gate-fails
check 1 "$(grep -c '::error::.*fail_on_weaker in rtly.toml is on' "$tmp/run/out")" gate-says
check yes "$(awk '
  /^::stop-commands::/ { if (off != "") bad = 1; off = substr($0, 18); n++ }
  off != "" && $0 == "::" off "::" { off = "" }
  off != "" && /^::(error|warning)::/ { bad = 1 }
  END { print (n > 0 && off == "" && !bad) ? "yes" : "no" }' "$tmp/run/out")" commands-back-before-own
check 1 "$(says 'e: proved before, now assumed')" gate-keeps-dependency
check 1 "$(says 'b: proved before, now missing')" gate-keeps-own
check 0 "$(says 'not be compared')" gate-not-mislabelled
compare OLD=1
check 1 "$(says 'needs rtly 0.14 or newer')" old-rtly
check 1 "$(says 'github.com/a/dep 1.0.0')" old-rtly-dependency
compare BROKEN=1
check 1 "$(says 'the base branch does not build')" base-broken
compare BASE_SHA=0000000000000000000000000000000000000000
check 0 $? never-fails
check 1 "$(grep -c '::warning::' "$tmp/run/out")" warns

exit $fail
