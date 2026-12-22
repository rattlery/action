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

[rtly](https://github.com/rattlery/rtly) is the package manager for [Rattle](https://github.com/anthropics/rattle), like pip, uv or cargo, and [Rattlery](https://rattlery.dev) is its registry. This action installs rtly in your workflow and publishes your package with the workflow's own OIDC identity, so there is no token or key to store. Anyone can then add it with `rtly add`. Publishing needs an x86-64 Linux runner. A project without Bazel also needs the Rattle toolchain on PATH:

```yaml
permissions:
  contents: read
  id-token: write

steps:
  - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
    with:
      persist-credentials: false
  - uses: rattlery/action@v0.2.2
  - run: |
      rtly toolchain install
      echo "$HOME/.rattle/bin" >> "$GITHUB_PATH"
  - run: rtly publish --yes
```

A Bazel project builds with `bazel` instead: set `publish: true` on the action and leave out the two `run` steps.

You can also pin the full commit SHA of the release:

```yaml
  - uses: rattlery/action@e01534c26fb705df985b062d651a2da6fdde45ff # v0.2.2
```

Once published, users install your package with:

```sh
rtly add your-scope/your-package
```

To install rtly without publishing, leave `publish` out. The later steps can then run `rtly add`, `rtly verify` and `rtly update`.

| Input | Meaning |
| --- | --- |
| `version` | rtly release to install, or `latest`. Default `v0.9.1`. |
| `publish` | `true` to publish. Default `false`. |
| `path` | Package folder. Default `.`. |
| `archive` | A prebuilt archive to publish instead of a folder. Publishes even when `publish` is false. |
| `signature` | Optional owner signature file made offline with `rtly sign`, for `archive`. |
| `claims` | Optional claims file. |

To publish a prebuilt archive, the workflow still logs in with its own OIDC identity and needs no toolchain:

```yaml
  - uses: rattlery/action@v0.2.2
    with:
      archive: dist/pkg.tar.gz
```

If you registered an owner key, also pass `signature`. The archive inputs need rtly v0.7.0 or newer.

[Docs](https://rattlery.dev/install) · [Why Rattlery](https://rattlery.dev/why) · [Security policy](.github/SECURITY.md)

Licensed under Apache-2.0.
