# Your own bazel steps

`toolchain: true` makes `bazel` in the later steps of the job use the Rattle toolchain. `MODULE.bazel` stays as it is, also when it points rattle at a folder on your own machine. It needs rtly 0.16.0 or newer. The [cache](cache.md) works as it does for `prove`.

The settings live in the job's temporary folder, and a small `bazel` first on `PATH` reads them. Call `bazel` or `bazelisk` by name, not by its full path. Your project and `~/.bazelrc` are not changed. Any other Bazel project built later in the same job fails. If you install Bazel yourself, do it before this action.

A self-hosted runner keeps the toolchain in `~/.rattle` and the cache in `~/.cache/rtly-bazel`. `cache: false` turns only the cache off.

```yaml
on: {pull_request: {}, push: {branches: [main]}}
permissions: {contents: read}
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with: {persist-credentials: false}
      - uses: rattlery/action@420594c195ec0554fd863d02d08b05bda5af9c86 # v0.11.0
        with:
          toolchain: true
      - run: bazel test //...
```
