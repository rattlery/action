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

[rtly](https://github.com/rattlery/rtly) is the package manager for [Rattle](https://github.com/anthropics/rattle), like pip, uv or cargo, and [Rattlery](https://rattlery.dev) is its registry. This action installs rtly in your workflow and publishes your package with the workflow's own OIDC identity, so there is no token or key to store. Anyone can then add it with `rtly add`. Publishing needs an x86-64 Linux runner with the Rattle toolchain on PATH.

```yaml
permissions:
  contents: read
  id-token: write

steps:
  - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
    with:
      persist-credentials: false
  - uses: rattlery/action@v0.1.6
    with:
      publish: true
```

For the strongest guarantee, pin the full commit SHA of the tag instead, since a tag can move:

```yaml
  - uses: rattlery/action@92dbd4c1f3eafdaebeb1967affc4e971800e76c7 # v0.1.6
    with:
      publish: true
```

Once published, users install your package with:

```sh
rtly add your-scope/your-package
```

To install rtly without publishing, leave `publish` out. The later steps can then run `rtly add`, `rtly verify` and `rtly update`.

Inputs are `version` (the rtly release to install), `publish` (`true` to publish) and `path` (the package folder).

| Input | Meaning |
| --- | --- |
| `archive` | A prebuilt archive to publish instead of a folder. Publishes even when `publish` is false. |
| `name` | Package name. Required with `archive`. |
| `package-version` | Package version. Required with `archive`. (`version` selects the rtly release.) |
| `signature` | Owner signature file made offline with `rtly sign`. Required with `archive`. |
| `claims` | Optional claims file. |

To publish an archive you built and signed offline, the workflow still logs in with its own OIDC identity:

```yaml
  - uses: rattlery/action@v0.1.6
    with:
      archive: dist/pkg.tar.gz
      name: your-scope/your-package
      package-version: 1.2.0
      signature: dist/pkg.sig
```

The archive inputs need an rtly release that has `rtly publish --archive`. Set `version` to one.

[Docs](https://rattlery.dev/install) · [Why Rattlery](https://rattlery.dev/why) · [Security policy](.github/SECURITY.md)

Licensed under Apache-2.0.
