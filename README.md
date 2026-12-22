<!-- markdownlint-disable MD033 -- centred header needs inline HTML -->
<h1 align="center">
  <img src=".github/logo.svg" width="72" alt="Rattlery"><br>
  action
</h1>

<p align="center">The GitHub Action for Rattle's package manager, rtly. Install it and publish Rattle packages to the Rattlery registry from CI with no token or key to store.</p>

<p align="center">
  <a href="https://github.com/rattlery/action/actions/workflows/ci.yml"><img alt="CI" src="https://img.shields.io/github/actions/workflow/status/rattlery/action/ci.yml?branch=main&style=flat&label=CI"></a>
  <a href="https://github.com/rattlery/action/releases"><img alt="Release" src="https://img.shields.io/github/v/tag/rattlery/action?style=flat&label=release"></a>
  <a href="LICENSE"><img alt="Licence" src="https://img.shields.io/badge/licence-Apache--2.0-blue?style=flat"></a>
  <a href="https://rattlery.dev"><img alt="rattlery.dev" src="https://img.shields.io/badge/rattlery.dev-open-15231D?style=flat"></a>
</p>

[rtly](https://github.com/rattlery/rtly) is the package manager for [Rattle](https://github.com/anthropics/rattle), like pip, uv or cargo, and [Rattlery](https://rattlery.dev) is its registry. This action installs rtly in your workflow, then proves your package or publishes it. It publishes with the workflow's own OIDC identity, so there is no token or key to store. Proving and publishing need an x86-64 Linux runner.

To publish, so anyone can `rtly add your-scope/your-package`:

```yaml
permissions:
  contents: read
  id-token: write

steps:
  - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
    with:
      persist-credentials: false
  - uses: rattlery/action@v0.3.0
  - run: |
      rtly toolchain install
      echo "$HOME/.rattle/bin" >> "$GITHUB_PATH"
  - run: rtly publish --yes
```

A project that brings its own Rattle through `local_path_override` can set `publish: true` on the action and leave out the two `run` steps. You can also pin the full commit SHA of the release:

```yaml
  - uses: rattlery/action@<full commit SHA> # v0.3.0
```

To prove every push and pull request without publishing, set `prove`. It installs the toolchain itself, writes the proof count to the job summary and needs no `id-token` permission, so it also runs on pull requests from forks:

```yaml
on: [push, pull_request]
permissions:
  contents: read

jobs:
  prove:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          persist-credentials: false
      - uses: rattlery/action@v0.3.0
        with:
          prove: true
          min-proved: 12 # optional
```

With neither `publish` nor `prove`, the later steps can run `rtly add`, `rtly verify` and `rtly update`.

| Input | Meaning |
| --- | --- |
| `version` | rtly release to install, or `latest`. Default `v0.9.2`. |
| `publish` | `true` to publish. Default `false`. |
| `path` | Package folder. Default `.`. |
| `prove` | `true` to build and prove without publishing. Default `false`. |
| `min-proved` | With `prove`, the lowest number of proved properties that passes. |
| `archive` | A prebuilt archive to publish instead of a folder. Publishes even when `publish` is false. |
| `signature` | Optional owner signature file made offline with `rtly sign`, for `archive`. |
| `claims` | Optional claims file. |

To publish a prebuilt archive, the workflow still logs in with its own OIDC identity and needs no toolchain:

```yaml
  - uses: rattlery/action@v0.3.0
    with:
      archive: dist/pkg.tar.gz
```

If you registered an owner key, also pass `signature`.

[Docs](https://rattlery.dev/install) · [Why Rattlery](https://rattlery.dev/why) · [Security policy](.github/SECURITY.md)

Licensed under Apache-2.0.
