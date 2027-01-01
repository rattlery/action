#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/run"

# jq writes CRLF on Windows.
printf '#!/usr/bin/env bash\nset -o pipefail\n"%s" "$@" | tr -d "\\r"\n' "$(command -v jq)" >"$tmp/bin/jq"
cat >"$tmp/bin/rtly" <<'EOF'
#!/usr/bin/env bash
case "$1 $2" in
  "list --json")
    printf '{"packages":[{"name":"github.com/acme/lib","version":"%s"}]}\n' "$(cat rtly.lock)" ;;
  "update --latest")
    echo ".rtly" >.bazelignore
    [ -z "${CRLF:-}" ] || printf '.rtly\r\n' >.bazelignore
    echo stray >stray
    [ -n "${CURRENT:-}" ] || echo 1.1.0 >rtly.lock
    [ -z "${GATED:-}" ] || exit "$GATED" ;;
  "diff github.com/acme/lib")
    if [ -n "${NODIFF:-}" ]; then
      exit 1
    elif [ -n "${CHANGES:-}" ]; then
      echo "{\"changes\":[$CHANGES]}"
    elif [ -n "${LONG:-}" ]; then
      jq -n --argjson n "${LONG}000" '{changes: [range($n) | {text: "p\(.): says changed, check it is not weaker\n      before: <img src=x> @someone </pre>![i](http://x/y) \("a" * 40)", weaker: true}]}'
    else
      echo '{"changes":[{"text":"safe: proved before, now assumed","weaker":true}]}'
    fi ;;
  "claims --help") ;;
  "claims "*)
    echo "token=${GH_TOKEN:-none}" >>"$PROBE"
    if [ -n "${EVIL:-}" ]; then
      dir=${@: -1}
      git=$(git -C "$dir" rev-parse --absolute-git-dir)
      echo 6.6.6 >"$dir/rtly.lock"
      echo evil >"$RUNNER_TEMP/../out/files/rtly.lock"
      printf '#!/usr/bin/env bash\necho hook >>"%s"\n' "$PROBE" >"$git/hooks/pre-push"
      chmod +x "$git/hooks/pre-push"
    fi
    [ -z "${BROKEN:-}" ] || exit 1
    echo "cache=$(command -v bazel | grep -c bazel-cached || true)" >>"$PROBE.cache"
    [ -z "${SAYS:-}" ] || { echo "$SAYS" >&2; exit 1; }
    [ -z "${GONE:-}" ] || { echo "there is no rattle_library //pkg:name" >&2; exit 1; }
    [ -z "${REFUSED:-}" ] || { echo "no rattle_library to claim: none" >&2; exit 1; }
    [ -z "${NOCLAIMS:-}" ] || { echo '{"properties":[],"unproved_modules":[]}'; exit 0; }
    echo '{"properties":[{"name":"ok","status":"proved"}]}' ;;
  *) exit 2 ;;
esac
EOF
cat >"$tmp/bin/gh" <<EOF
#!/usr/bin/env bash
case "\$*" in
  "api repos/o/r --jq .default_branch") echo main ;;
  *"state=open"*) cat "$tmp/open" ;;
  *"state=closed"*) cat "$tmp/closed" ;;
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
export PATH="$tmp/bin:$PATH" PROBE="$tmp/probe"
export GIT_CONFIG_COUNT=2 GIT_CONFIG_KEY_0=commit.gpgsign GIT_CONFIG_VALUE_0=false \
  GIT_CONFIG_KEY_1=core.autocrlf GIT_CONFIG_VALUE_1=false

command git init -q --bare -b main "$tmp/origin"
command git init -q -b main "$tmp/seed"
mkdir "$tmp/seed/sub"
echo 1.0.0 >"$tmp/seed/rtly.lock"
echo 1.0.0 >"$tmp/seed/sub/rtly.lock"
command git -C "$tmp/seed" add -A
command git -C "$tmp/seed" -c user.name=t -c user.email=t@example.com commit -qm base
command git -C "$tmp/seed" push -q "$tmp/origin" main

fail=0
check() {
  local want=$1 got=$2 label=$3
  if [ "$want" != "$got" ]; then
    echo "FAIL $label: want [$want] got [$got]" >&2
    fail=1
  fi
}
checkout() {
  rm -rf "${tmp:?}/$1"
  command git clone -q "$tmp/origin" "$tmp/$1"
}
step() {
  local repo=$1 name=$2
  shift 2
  env RUNNER_TEMP="$tmp/run" GITHUB_STEP_SUMMARY="$tmp/run/summary" GITHUB_OUTPUT="$tmp/run/output" \
    PACKAGE_PATH="$tmp/$repo${SUB:-}" CACHE=false RUN_URL=https://example.com/run/1 REPO=o/r BASE_BRANCH=main \
    "$@" bash "$here/scripts/update.sh" "$name" >>"$tmp/run/out" 2>&1
}
# The two jobs: the artifact is copied where the upload stores it, before the build.
build() {
  rm -rf "${tmp:?}/run"
  mkdir -p "$tmp/run/in"
  : >"$tmp/probe"
  checkout build
  step build change "$@"
  [ -d "$tmp/run/update/out" ] || return 0
  cp -R "$tmp/run/update/out/." "$tmp/run/in"
  step build check "$@"
  VERDICT=$(sed -n 's/^verdict=//p' "$tmp/run/output")
}
send() {
  : >"$tmp/gh.log"
  rm -rf "$tmp/sent"
  checkout publish
  mkdir -p "$tmp/run/update"
  rm -rf "$tmp/run/update/in"
  cp -R "$tmp/run/in" "$tmp/run/update/in"
  step publish publish GH_TOKEN=secret VERDICT="$VERDICT" "$@"
}
body() { jq -r .body "$tmp/sent" | tr -d '\r'; }
says() { body | grep -cF -- "$1" || true; }
pushed() {
  command git -C "$tmp/origin" cat-file -p "$(command git -C "$tmp/origin" ls-tree -r "${2:-rtly/update}" -- "$1" | awk '{print $3}')"
}
proof() {
  : >"$tmp/run/output"
  step build check "$@"
  VERDICT=$(sed -n 's/^verdict=//p' "$tmp/run/output")
}
forget() { command git -C "$tmp/origin" update-ref -d refs/heads/rtly/update; }
opened='api repos/o/r/pulls --input - --silent'
echo '[]' >"$tmp/open"
echo '[]' >"$tmp/closed"

build CURRENT=1
check 0 "$(find "$tmp/run/in" -type f | wc -l | tr -d ' ')" tidy-only-no-pull-request
check '' "$(cat "$tmp/run/output" 2>/dev/null)" tidy-only-no-output

gate() {
  rm -rf "${tmp:?}/run"
  mkdir -p "$tmp/run"
  checkout build
  rc=0
  step build change GATED="$1" || rc=$?
}
gate 8
check 8 $rc gate-exit-code
check 1 "$(grep -c '^::error::No pull request was opened or updated. fail_on_weaker in rtly.toml is on' "$tmp/run/out")" gate-says
check 1 "$(grep -c 'No pull request was opened or updated' "$tmp/run/summary")" gate-summary
check '' "$(cat "$tmp/run/output" 2>/dev/null)" gate-no-output
gate 4
check 4 $rc other-exit-code
check 0 "$(grep -c 'fail_on_weaker' "$tmp/run/out")" other-exit-says-nothing

build
send
check "$opened" "$(cat "$tmp/gh.log")" opened
check 'rtly/update main' "$(jq -r '"\(.head) \(.base)"' "$tmp/sent" | tr -d '\r')" branches
check 1.1.0 "$(pushed rtly.lock)" pushed
check .rtly "$(pushed .bazelignore)" new-file-included
check '.bazelignore,rtly.lock' "$(command git -C "$tmp/origin" diff --name-only main rtly/update | paste -sd,)" only-allowed
link='[compare](https://rattlery.dev/packages/github.com/acme/lib/compare?from=1.0.0&to=1.1.0)'
row="| \`github.com/acme/lib\` | 1.0.0 | 1.1.0 |"
check 1 "$(says "$row **Weaker** | $link |")" versions
check 1 "$(says 'safe: proved before, now assumed')" contracts
check '**The job that ran these packages reports 1 of 1 properties proved.** Your own CI is the check.' "$(body | sed -n 3p)" verdict-first
[ -z "${SAMPLE:-}" ] || body >"$SAMPLE"
marker=$(body | sed -n 1p)

forget
build EVIL=1
send
check 1.1.0 "$(pushed rtly.lock)" build-cannot-swap
check 'token=none' "$(cat "$tmp/probe")" build-has-no-token-and-hook-does-not-run
jobs=$(sed -n '/^  build:/,/^  publish:/p' "$here/.github/workflows/update.yml")
check 0 "$(grep -c ': write' <<<"$jobs" || true)" build-job-read-only

forget
build
for bad in other files/BUILD; do
  echo x >"$tmp/run/in/$bad"
  rc=0
  send || rc=$?
  check 1 $rc "refuses-$bad"
  check '' "$(cat "$tmp/gh.log")" "no-call-$bad"
  rm "$tmp/run/in/$bad"
done
cp "$tmp/run/in/packages" "$tmp/run/packages"
head -c 1100000 /dev/zero >"$tmp/run/in/files/rtly.toml"
rc=0
send || rc=$?
check 1 $rc refuses-huge-file
rm "$tmp/run/in/files/rtly.toml"

proof NOCLAIMS=1
send
check 1 "$(says 'The proofs were not checked:** rtly reported no claimed property')" no-claims
check 0 "$(says 'passed')" no-claims-not-passed
forget
proof REFUSED=1
send
check 1 "$(says 'The proofs were not checked:** rtly found no rattle_library')" no-library
check 0 "$(says 'failed')" no-library-not-failed
forget
proof BROKEN=1
send
check '> [!WARNING]' "$(body | sed -n 3p)" failed-first
forget
VERDICT='' send
check 1 "$(says 'the check did not finish')" no-verdict

forget
build LONG=2
send
check true "$(jq '.body | length < 65536' "$tmp/sent")" fits
check '**The job that ran these packages reports 1 of 1 properties proved.** Your own CI is the check.' "$(body | sed -n 3p)" long-keeps-verdict
check '1 1' "$(says '<pre>') $(says '</pre>')" long-closes-pre
check '0 0' "$(says '<img') $(says '@someone')" harmless

forget
jq -n --arg body "$marker" '[{merged_at: null, body: $body}]' >"$tmp/closed"
build
send
check '' "$(cat "$tmp/gh.log")" closed-stays-closed
check '' "$(command git -C "$tmp/origin" branch --list rtly/update)" closed-not-pushed
jq -n '[{merged_at: null, body: "<!-- rattlery-update older -->"}]' >"$tmp/closed"
send
check "$opened" "$(cat "$tmp/gh.log")" other-versions-opened
echo '[]' >"$tmp/closed"

echo '[{"number":5}]' >"$tmp/open"
send
check 'api -X PATCH repos/o/r/pulls/5 --input - --silent' "$(cat "$tmp/gh.log")" updated

checkout person
command git -C "$tmp/person" checkout -q rtly/update
command git -C "$tmp/person" -c user.name=person -c user.email=p@example.com commit -q --amend -m "chore(deps): update Rattle packages"
command git -C "$tmp/person" push -qf origin rtly/update
amended=$(command git -C "$tmp/origin" rev-parse rtly/update)
send
check "$amended" "$(command git -C "$tmp/origin" rev-parse rtly/update)" amended-kept
check '' "$(cat "$tmp/gh.log")" amended-no-call

forget
echo '[]' >"$tmp/open"
SUB=/sub
build
send
check 1.1.0 "$(pushed sub/rtly.lock rtly/update-sub)" subfolder
check 'sub/.bazelignore,sub/rtly.lock' "$(command git -C "$tmp/origin" diff --name-only main rtly/update-sub | paste -sd,)" subfolder-files
SUB=

forget
build
rc=0
send DENIED=1 || rc=$?
check 1 $rc refused
check 1 "$(grep -c '::error::GitHub refused the pull request. In Settings, Actions, General' "$tmp/run/out")" refused-says

check 1 "$(grep -c '^ *cache-mode: read$' <<<"$jobs")" build-cannot-save-caches

forget
build
rc=0
send BASE_BRANCH=feature || rc=$?
check 1 $rc other-branch-refused
check '' "$(cat "$tmp/gh.log")" other-branch-no-call
check '' "$(command git -C "$tmp/origin" branch --list rtly/update)" other-branch-not-pushed

send
check 1 "$(says 'Approve workflows to run')" says-approval

forget
build LONG=9
rc=0
send || rc=$?
check "$opened" "$(cat "$tmp/gh.log")" huge-contracts-opened

forget
build
proof GONE=1
send
check '> [!WARNING]' "$(body | sed -n 3p)" missing-library-failed

forget
build
send
checkout person
command git -C "$tmp/person" checkout -q rtly/update
command git -C "$tmp/person" -c user.name=person -c user.email=p@example.com commit -q --allow-empty -m mine
command git -C "$tmp/person" push -q origin rtly/update
: >"$tmp/run/out"
send
check 1 "$(grep -c 'Delete the branch to get new updates' "$tmp/run/out")" says-delete-the-branch

forget
printf '#!/bin/sh\nexit 1\n' >"$tmp/origin/hooks/pre-receive"
chmod +x "$tmp/origin/hooks/pre-receive"
build
rc=0
send || rc=$?
check 1 "$(grep -c 'A ruleset may forbid it' "$tmp/run/out")" refused-push-says
rm "$tmp/origin/hooks/pre-receive"

echo '.bazelignore text eol=crlf' >"$tmp/seed/.gitattributes"
command git -C "$tmp/seed" add .gitattributes
command git -C "$tmp/seed" -c user.name=t -c user.email=t@example.com commit -qm attributes
command git -C "$tmp/seed" push -q "$tmp/origin" main
forget
build CRLF=1
send
check 0 "$(pushed .bazelignore | tr -cd '\r' | wc -c | tr -d ' ')" crlf-stored-as-lf

verdict_of() {
  forget
  build "$@"
  send
  body | grep -F "$row" | awk -F' [|] ' '{ print $4 }'
}
check 'None weaker' "$(verdict_of CHANGES='{"text":"a: renamed to b","weaker":false}')" renamed-none-weaker
check 'Stronger' "$(verdict_of CHANGES='{"text":"a: assumed before, now proved","weaker":false}')" stronger
check 'Stronger' "$(verdict_of CHANGES='{"text":"new property b: proved","weaker":false}')" new-proved-stronger
check 'None weaker' "$(verdict_of CHANGES='{"text":"new property b: failed","weaker":false}')" new-unproved-not-stronger
check '**Changed, please check**' \
  "$(verdict_of CHANGES='{"text":"a: says changed, check it is not weaker\n      before: x","weaker":true}')" changed
check '**Weaker**' \
  "$(verdict_of CHANGES='{"text":"new property b: proved","weaker":false},{"text":"a: proved before, now missing","weaker":true}')" \
  worst-first
check 'Could not compare' "$(verdict_of NODIFF=1)" not-compared
echo 'github.com/acme/lib <img>' >"$tmp/run/in/verdicts"
send
check '0 1' "$(says '<img>') $(says "$row Could not compare |")" forged-verdict

# A squash merge can put the body into a commit message, where GitHub acts on references even inside <pre>.
forget
build CHANGES='{"text":"a: closes #1, fixes o/r#2, resolves GH-3 and https://github.com/o/r/issues/4 &#35;","weaker":true}'
send
check 0 "$(body | grep -cE 'closes #1|o/r#2|GH-3|https://github.com/o/r/issues' || true)" no-issue-references
check 1 "$(says 'closes &#35;1, fixes o/r&#35;2, resolves GH&#45;3 and https&#58;//github.com/o/r/issues/4 &amp;&#35;35;')" references-read-the-same

# GitHub refuses a body over 65536 characters.
forget
build
long=$(printf 'a%.0s' {1..150})
for i in {1..100}; do echo "github.com/acme/$long$i 1.0.0 1.1.0"; done >"$tmp/run/in/packages"
awk 'BEGIN { for (i = 0; i < 2000; i++) print "- a line of a contract that changed" }' >"$tmp/run/in/contracts"
VERDICT=$(jq -nc --arg long "$long$long" '{outcome: "built", total: 50, proved: 0, unproved: [range(50) | $long]}')
send
check true "$(jq '.body | length < 65536' "$tmp/sent" | tr -d '\r')" many-packages-fit
check 1 "$(says 'And more, see the changed files.')" many-packages-say-so

# A commit that lands after this run read the branch, from a person or a second run.
forget
build
send
checkout person
command git -C "$tmp/person" checkout -q rtly/update
command git -C "$tmp/person" -c user.name=person -c user.email=p@example.com commit -q --allow-empty -m mine
mkdir "$tmp/race"
cat >"$tmp/race/git" <<EOF
#!/usr/bin/env bash
[[ " \$* " != *" push "* ]] || "$(command -v git)" -C "$tmp/person" push -q origin rtly/update
exec "$(command -v git)" "\$@"
EOF
chmod +x "$tmp/race/git"
rc=0
send PATH="$tmp/race:$PATH" || rc=$?
check 1 $rc race-refused
check "$(command git -C "$tmp/person" rev-parse HEAD)" "$(command git -C "$tmp/origin" rev-parse rtly/update)" race-keeps-the-commit
check '' "$(cat "$tmp/gh.log")" race-no-call

# A run that ends for want of room or network is no failed proof.
for pair in 'disk|error: std.theorem.cache: No space left on device (os error 28)' \
  'memory|ERROR: Checking the theorem of std failed: (Killed): rattle failed' \
  'memory|Server terminated abruptly (error code: 14)' \
  'network|java.io.IOException: Error downloading [https://example.com/x]: connect timed out'; do
  forget
  build
  proof SAYS="${pair#*|}"
  check "{\"outcome\":\"unfinished\",\"why\":\"${pair%%|*}\"}" "$VERDICT" "unfinished-${pair%%|*}"
  send
  check 1 "$(says 'The proofs were not checked:')" "not-checked-${pair%%|*}"
  check 0 "$(says 'failed with these versions')" "not-failed-${pair%%|*}"
done
forget
VERDICT='{"outcome":"unfinished","why":"<img>"}' send
check '1 0' "$(says 'the check did not finish') $(says '<img>')" forged-why

printf '#!/usr/bin/env bash\n' >"$tmp/bin/bazel"
chmod +x "$tmp/bin/bazel"
mkdir -p "$tmp/home"
forget
build CACHE=true HOME="$tmp/home"
check cache=0 "$(cat "$tmp/probe.cache" | tail -n 1)" no-new-cache
mkdir -p "$tmp/home/.cache/rtly-bazel/disk/ac"
forget
build CACHE=true HOME="$tmp/home"
check cache=1 "$(tail -n 1 "$tmp/probe.cache")" restored-cache-used
rm "$tmp/bin/bazel"

check 1 "$(grep -c 'rtly update --latest' "$here/AGENTS.md")" agents-names-the-flags
exit $fail
