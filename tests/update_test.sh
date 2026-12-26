#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/run"

# jq writes CRLF on Windows.
printf '#!/usr/bin/env bash\n"%s" "$@" | tr -d "\\r"\n' "$(command -v jq)" >"$tmp/bin/jq"
cat >"$tmp/bin/rtly" <<'EOF'
#!/usr/bin/env bash
case "$1 $2" in
  "list --json")
    printf '{"packages":[{"name":"github.com/acme/lib","version":"%s"}]}\n' "$(cat rtly.lock)" ;;
  "update --latest")
    [ -n "${CURRENT:-}" ] && exit 0
    echo 1.1.0 >rtly.lock
    echo "Updated github.com/acme/lib 1.0.0 to 1.1.0"
    echo "Warning: github.com/acme/lib 1.1.0 weakens a contract (1 change). See them with rtly diff github.com/acme/lib 1.0.0 1.1.0" ;;
  "diff github.com/acme/lib")
    echo '{"changes":[{"text":"safe: proved before, now assumed","weaker":true}]}' ;;
  "claims "*)
    [ -z "${BROKEN:-}" ] || exit 1
    echo '{"properties":[{"name":"ok","status":"proved"}]}' ;;
  *) exit 2 ;;
esac
EOF
cat >"$tmp/bin/gh" <<EOF
#!/usr/bin/env bash
case "\$*" in
  *"pulls?"*) cat "$tmp/pulls" ;;
  *)
    echo "\$*" >>"$tmp/gh.log"
    cat >"$tmp/sent"
    if [ -n "\${DENIED:-}" ]; then
      echo "gh: GitHub Actions is not permitted to create or approve pull requests. (HTTP 403)" >&2
      exit 1
    fi
    ;;
esac
EOF
chmod +x "$tmp/bin/"*
export PATH="$tmp/bin:$PATH"

git() { command git -C "$tmp/repo" "$@"; }
command git init -q --bare "$tmp/origin"
command git init -q "$tmp/repo"
git config user.name t
git config user.email t@example.com
git config commit.gpgsign false
echo 1.0.0 >"$tmp/repo/rtly.lock"
git add -A
git commit -qm base
git remote add origin "$tmp/origin"

fail=0
check() {
  local want=$1 got=$2 label=$3
  if [ "$want" != "$got" ]; then
    echo "FAIL $label: want [$want] got [$got]" >&2
    fail=1
  fi
}
run() {
  local step=$1
  shift
  env RUNNER_TEMP="$tmp/run" GITHUB_STEP_SUMMARY="$tmp/run/summary" PACKAGE_PATH="$tmp/repo" RUN_URL=https://example.com/run/1 \
    REPO=o/r BASE_BRANCH=main "$@" bash "$here/scripts/update.sh" "$step" >"$tmp/run/out" 2>&1
}
fresh() {
  git checkout -q --detach "$base"
  : >"$tmp/gh.log"
  : >"$tmp/run/summary"
}
says() { grep -cF -- "$1" "$tmp/run/update/body.md" || true; }
base=$(git rev-parse HEAD)
echo '[]' >"$tmp/pulls"

fresh
run update CURRENT=1
check 0 $? current
run publish
check '' "$(cat "$tmp/gh.log")" nothing-opened
check '' "$(command git -C "$tmp/origin" branch --list)" nothing-pushed

run update
check 0 $? updates
check 1 "$(says "- \`github.com/acme/lib\` 1.0.0 to 1.1.0")" versions
check 1 "$(says 'safe: proved before, now assumed')" contracts
check 1 "$(says 'The build passed: 1 of 1 properties proved.')" proved
check 0 "$(says 'failed')" no-warning
[ -z "${SAMPLE:-}" ] || cp "$tmp/run/update/body.md" "$SAMPLE"
run publish
check 'api repos/o/r/pulls --input - --silent' "$(cat "$tmp/gh.log")" opened
check 'rtly/update main' "$(jq -r '"\(.head) \(.base)"' "$tmp/sent")" branches
check 1.1.0 "$(command git -C "$tmp/origin" show rtly/update:rtly.lock)" pushed

fresh
echo '[{"number":5}]' >"$tmp/pulls"
run update BROKEN=1
check 0 $? broken-still-green
check '> [!WARNING]' "$(head -n 1 "$tmp/run/update/body.md")" warning-first
run publish
check 'api -X PATCH repos/o/r/pulls/5 --input - --silent' "$(cat "$tmp/gh.log")" updated

git checkout -q --detach origin/rtly/update
git commit -qm mine --allow-empty
git push -q origin HEAD:refs/heads/rtly/update
fresh
run update
run publish
check '' "$(cat "$tmp/gh.log")" someone-elses-commit-kept
check mine "$(command git -C "$tmp/origin" log -1 --format=%s rtly/update)" not-overwritten

command git -C "$tmp/origin" branch -q -D rtly/update
echo '[]' >"$tmp/pulls"
fresh
run update
rc=0
run publish DENIED=1 || rc=$?
check 1 $rc refused
check 1 "$(grep -c '::error::GitHub refused the pull request. In Settings, Actions, General' "$tmp/run/out")" refused-says

exit $fail
