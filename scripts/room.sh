#!/usr/bin/env bash
set -euo pipefail
[ "${RUNNER_OS:-}" = Linux ] && [ "${RUNNER_ENVIRONMENT:-}" = github-hosted ] && [ ! -f /.dockerenv ] || exit 0
mode=${FREE_DISK:-auto}
case ${mode,,} in
  true) ;;
  false) exit 0 ;;
  *)
    [ "${mode,,}" = auto ] || echo "::warning::free-disk must be auto, true or false, so auto is used: $mode"
    # A job that proves nothing, such as an audit, keeps its tools.
    [ "${PROVES:-false}" = true ] || exit 0
    # A restored disk cache is keyed on the compiler, and then the standard library is not proved again.
    cache=${CACHE:-true}
    if [ "${cache,,}" = true ] && [ -n "$(ls -A "$HOME/.cache/rtly-bazel/disk" 2>/dev/null)" ]; then
      exit 0
    fi
    ;;
esac

# A first proof writes about 16 GB.
need=$((20 * 1024 * 1024))
free_kb() { df -Pk "$HOME" | awk 'NR == 2 { print $4 }'; }
before=$(free_kb)
now=$before
removed=
start=$SECONDS
# Largest first, but .NET last, since later steps are the likeliest to use it.
for tool in "Android SDK:/usr/local/lib/android" "Haskell:/usr/local/.ghcup" "Swift:/usr/share/swift" \
  "CodeQL:/opt/hostedtoolcache/CodeQL" ".NET:/usr/share/dotnet"; do
  [ "$now" -lt "$need" ] || break
  path=${ROOM_ROOT:-}${tool#*:}
  [ -d "$path" ] || continue
  sudo -n rm -rf "$path" || continue
  removed+="${removed:+, }${tool%%:*}"
  now=$(free_kb)
done
[ -n "$removed" ] || exit 0
gb() { echo $((($1 + 524288) / 1048576)); }
echo "Made room: removed $removed, which freed $(gb $((now - before))) GB in $((SECONDS - start)) s" \
  "($(gb "$now") GB free). free-disk: false keeps them."
