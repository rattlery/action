<!-- markdownlint-disable MD033 -- centred header needs inline HTML -->
<h1 align="center">
  <img src=".github/logo.svg" width="72" alt="Rattlery"><br>
  action
</h1>

<p align="center">The GitHub Action for Rattle's package manager, rtly. Prove your package in CI, then publish it with no token or key to store.</p>

<p align="center">
  <a href="https://github.com/rattlery/action/actions/workflows/ci.yml"><img alt="CI" src="https://img.shields.io/github/actions/workflow/status/rattlery/action/ci.yml?branch=main&style=flat&label=CI"></a>
  <a href="https://github.com/rattlery/action/releases"><img alt="Release" src="https://img.shields.io/github/v/tag/rattlery/action?style=flat&label=release"></a>
  <a href="LICENSE"><img alt="Licence" src="https://img.shields.io/badge/licence-Apache--2.0-blue?style=flat"></a>
  <a href="https://rattlery.dev"><img alt="rattlery.dev" src="https://img.shields.io/badge/rattlery.dev-open-15231D?style=flat"></a>
</p>

[rtly](https://github.com/rattlery/rtly) is the package manager for [Rattle](https://github.com/anthropics/rattle), like pip, uv or cargo, and [Rattlery](https://rattlery.dev) is its registry. This action installs rtly, then proves your package or publishes it from an x86-64 Linux runner.

## Prove pull requests

It works on forks too. The job summary lists every property and whether it is proved.

```yaml
on: {pull_request: {}, push: {branches: [main]}}
permissions: {contents: read}
jobs:
  prove:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
      - uses: rattlery/action@v0.5.0
        with:
          prove: true
```

On `ubuntu-latest`, a package with 4 properties took 9 min 27 s with no cache. A rerun with the cache took 1 min 37 s.

The cache is keyed on the compiler, the Bazel version and `rtly.lock`. A project with no `rtly.lock` gets a new cache each week. Only a push or a manual run on the default branch saves it, so keep the `push` trigger above. One entry is about 2.2 GB of the 10 GB GitHub gives a repository. `cache: false` turns it off.

## Run your own bazel steps

`toolchain: true` makes `bazel` in the later steps of the job use the Rattle toolchain. `MODULE.bazel` stays as it is, also when it points rattle at a folder on your own machine. It needs rtly 0.16.0 or newer. The cache works as it does for `prove`.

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
      - uses: rattlery/action@v0.6.0
        with:
          version: v0.16.0
          toolchain: true
      - run: bazel test //...
```

## Contract changes on pull requests

The job summary and one comment per package name the package and the commit. They list what got weaker, stronger, new or gone against the base branch. They also list changed contract texts to check, and dependency updates that change a contract.

The comment needs the line `pull-requests: write` under `permissions`. Without it the job passes and the summary still has the report. If a later push cannot be compared, the comment says so. It never fails the job. Pull requests from forks get the summary only.

```yaml
on: pull_request
permissions: {contents: read, pull-requests: write}
jobs:
  contracts:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
      - uses: rattlery/action@v0.5.0
        with:
          prove: true
          contracts: true
```

## Publish

`rtly init --ci` writes `rattlery.json` and a full publish workflow for you, on Windows, macOS and Linux. Then a version tag publishes, and the workflow's OIDC identity signs you in. The short form is:

```yaml
on: {push: {tags: [v*]}}
permissions: {contents: read, id-token: write}
jobs:
  publish:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
      - uses: rattlery/action@v0.5.0
      - run: |
          rtly toolchain install
          echo "$HOME/.rattle/bin" >> "$GITHUB_PATH"
      - run: rtly publish --yes
```

Pin a tag, or a full commit SHA. [action.yml](action.yml) lists all inputs, such as `min-proved` and `path`.

[Pull request labels](docs/labels.md) · [README badges](docs/badges.md) · [Docs](https://rattlery.dev/publish-actions) · [Why Rattlery](https://rattlery.dev/why) · [Security policy](.github/SECURITY.md)

Licensed under Apache-2.0.
