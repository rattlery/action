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

Prove every pull request, forks included. The job summary shows how many properties are proved:

```yaml
on: pull_request
permissions:
  contents: read
jobs:
  prove:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
      - uses: rattlery/action@v0.3.0
        with:
          prove: true
```

The summary also lists every property and, with a `rattlery.json`, the badge lines for your README.

## Pull request labels

From v0.4.0 the step has the outputs `proved`, `total` and `label`. To label pull requests, give the job `pull-requests: write`, give the step `id: proofs` and add this step. Forks get a read-only token, so it skips them:

```yaml
- if: always() && steps.proofs.outputs.label && github.event.pull_request.head.repo.full_name == github.repository
  env:
    GH_TOKEN: ${{ github.token }}
    LABEL: ${{ steps.proofs.outputs.label }}
    LABELS: repos/${{ github.repository }}/issues/${{ github.event.number }}/labels
  run: |
    gh api "$LABELS" --jq '.[].name | select(startswith("proofs: "))' |
      while read -r old; do gh api -X DELETE "$LABELS/${old// /%20}" --silent; done
    gh api "$LABELS" -f "labels[]=$LABEL" --silent
```

## Publish

The workflow's own OIDC identity signs you in. Pin a tag, or a commit as `rattlery/action@<full commit SHA> # v0.3.0`.

```yaml
permissions:
  contents: read
  id-token: write
steps:
  - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
  - uses: rattlery/action@v0.3.0
  - run: |
      rtly toolchain install
      echo "$HOME/.rattle/bin" >> "$GITHUB_PATH"
  - run: rtly publish --yes
```

A publish through `publish` or `archive` ends with a job summary. Show your package's result in its README:

```markdown
[![Rattlery](https://rattlery.dev/badge/OWNER/NAME/tier.svg)](https://rattlery.dev/packages/OWNER/NAME)
```

| Input | Meaning |
| --- | --- |
| `prove` | `true` to build and prove without publishing. |
| `min-proved` | With `prove`, the lowest number of proved properties that passes. |
| `publish` | `true` to publish from this step, for a project that brings its own Rattle. |
| `path` | Package folder. Default `.`. |

[All inputs](action.yml) · [Docs](https://rattlery.dev/publish-actions) · [Why Rattlery](https://rattlery.dev/why) · [Security policy](.github/SECURITY.md)

Licensed under Apache-2.0.
