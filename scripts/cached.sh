#!/usr/bin/env bash
# rtly can ignore every rc file, so the cache flags go on Bazel's command line.
cached_bazel() {
  local cache=${CACHE:-true} real
  [ "${cache,,}" = true ] && real=$(command -v bazel) || return 0
  mkdir -p "$RUNNER_TEMP/bazel-cached"
  cat >"$RUNNER_TEMP/bazel-cached/bazel" <<EOF
#!/usr/bin/env bash
case " \$* " in
  *" build "* | *" test "*)
    exec "$real" "\$@" "--disk_cache=$HOME/.cache/rtly-bazel/disk" "--repository_cache=$HOME/.cache/rtly-bazel/repos"
    ;;
esac
exec "$real" "\$@"
EOF
  chmod +x "$RUNNER_TEMP/bazel-cached/bazel"
  PATH="$RUNNER_TEMP/bazel-cached:$PATH"
}
