<!-- markdownlint-disable MD033 -- centred header needs inline HTML -->
<h1 align="center">
  <img src=".github/logo.svg" width="72" alt="Rattlery"><br>
  action
</h1>

<p align="center">Publish Rattle packages to Rattlery from GitHub Actions with the workflow's own identity.</p>

<p align="center">
  <a href="https://github.com/rattlery/action/actions/workflows/ci.yml"><img alt="CI" src="https://img.shields.io/github/actions/workflow/status/rattlery/action/ci.yml?branch=main&style=flat&label=CI"></a>
  <a href="https://github.com/rattlery/action/releases"><img alt="Release" src="https://img.shields.io/github/v/tag/rattlery/action?style=flat&label=release"></a>
  <a href="LICENSE"><img alt="Licence" src="https://img.shields.io/badge/licence-Apache--2.0-blue?style=flat"></a>
  <a href="https://rattlery.dev"><img alt="rattlery.dev" src="https://img.shields.io/badge/rattlery.dev-open-15231D?style=flat"></a>
</p>

The action installs [rtly](https://github.com/rattlery/rtly) and publishes your package with the workflow's own OIDC identity, so there is no token or key to store. Publishing needs an x86-64 Linux runner with the Rattle toolchain on PATH.

```yaml
permissions:
  contents: read
  id-token: write

steps:
  - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
    with:
      persist-credentials: false
  - uses: rattlery/action@c918dc87d834fcdd3aa99305b6d915c9805d8076 # v0.1.1
    with:
      publish: true
```

Pin to the full SHA, as above. The tag form `rattlery/action@v0.1.1` works too, but a tag can move.

Inputs are `version` (the rtly release to install), `publish` (`true` to publish) and `path` (the package folder).

[Docs](https://rattlery.dev/install) · [Why Rattlery](https://rattlery.dev/why) · [Security policy](.github/SECURITY.md)

Licensed under Apache-2.0.
