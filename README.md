<!-- markdownlint-disable MD033 -- centred header needs inline HTML -->
<h1 align="center">
  <img src=".github/logo.svg" width="72" alt="Rattlery"><br>
  action
</h1>

<p align="center">The GitHub Action for Rattle's package manager, rtly. Prove your package in CI, then publish it with no token or key to store.</p>

<p align="center">
  <a href="https://github.com/rattlery/action/actions/workflows/ci.yml"><img alt="CI" src="https://img.shields.io/github/actions/workflow/status/rattlery/action/ci.yml?branch=main&style=flat&label=CI"></a>
  <a href="https://github.com/rattlery/action/actions/workflows/codeql.yml"><img alt="CodeQL" src="https://img.shields.io/github/actions/workflow/status/rattlery/action/codeql.yml?branch=main&style=flat&label=CodeQL"></a>
  <a href="https://scorecard.dev/viewer/?uri=github.com/rattlery/action"><img alt="OpenSSF Scorecard" src="https://img.shields.io/ossf-scorecard/github.com/rattlery/action?style=flat&label=OpenSSF%20Scorecard"></a>
  <a href="https://github.com/rattlery/action/releases"><img alt="Release" src="https://img.shields.io/github/v/tag/rattlery/action?style=flat&label=release"></a>
  <a href="https://github.com/marketplace/actions/rattlery"><img alt="Marketplace" src="https://img.shields.io/badge/Marketplace-Rattlery-2f6f4e?style=flat&logo=github&logoColor=white"></a>
  <a href="LICENSE"><img alt="Licence" src="https://img.shields.io/badge/licence-Apache--2.0-blue?style=flat"></a>
</p>

[rtly](https://github.com/rattlery/rtly) is the package manager for [Rattle](https://github.com/anthropics/rattle), like pip, uv or cargo, and [Rattlery](https://rattlery.dev) is its registry. This action installs rtly, then proves your package or publishes it from an x86-64 Linux runner.

The `rtly-version` output is the version it installed.

rtly downloads its Rattle compiler only after a yes, and in CI there's nobody to ask. Using this action is that yes: it sets `RTLY_DOWNLOAD_COMPILER=1` for the rest of the job, unless you've set the variable yourself. In a job without the action, set `env: {RTLY_DOWNLOAD_COMPILER: 1}` or run `rtly toolchain install` first.

## Prove pull requests

It works on forks too. The job summary lists every property and whether it is proved, and adds rtly's proof report when your rtly can write one. A failed proof shows the last lines of the log instead of the list. With rtly 0.19 and later, a folder without `MODULE.bazel` has no proof claims, so any `min-proved` above 0 fails there.

```yaml
on: {pull_request: {}, push: {branches: [main]}}
permissions: {contents: read}
jobs:
  prove:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with: {persist-credentials: false}
      - uses: rattlery/action@420594c195ec0554fd863d02d08b05bda5af9c86 # v0.11.0
        with: {prove: true}
```

Proving needs about 16 GB of memory, which GitHub's standard runner has in public repositories but not in private ones (8 GB), so there set `runs-on` to a larger runner of yours, such as `runs-on: my-16gb-runner`. A first proof also needs about 16 GB of disk, so with under 20 GB free on a GitHub-hosted runner and no restored cache the action removes preinstalled tools such as the Android SDK; `free-disk: true` does that in any job, and `false` keeps them.

## Publish

`rtly init --ci` writes `rattlery.json` and a full publish workflow for you, on Windows, macOS and Linux. Then a version tag publishes, and the workflow's OIDC identity signs you in. It also writes `rtly-test.yml`, which already proves every pull request, so do not add the prove workflow above as well. At the hourly publish limit, rtly 0.18 and later waits up to 65 minutes unless the job sets `RTLY_WAIT_FOR_LIMIT: 0`. The short form is below. `rtly publish` proves in a later step, so `free-disk: true` makes room for it on a runner short of disk.

```yaml
on: {push: {tags: ["v[0-9]+.[0-9]+.[0-9]+*"]}}
permissions: {contents: read, id-token: write}
jobs:
  publish:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with: {persist-credentials: false}
      - uses: rattlery/action@420594c195ec0554fd863d02d08b05bda5af9c86 # v0.11.0
        with: {free-disk: true}
      - name: Check the tag against rattlery.json
        if: github.ref_type == 'tag'
        env:
          REF: ${{ github.ref_name }}
        run: |
          version="$(tr -d ' \t\r\n' <rattlery.json |
            sed 's/{[^{}]*"manifest":[^{}]*}//g' |
            sed -n 's/.*"version":"\([^"]*\)".*/\1/p')"
          tag="${REF#}"
          if [ -n "$REF" ] && [ -z "$version" ]; then
            echo "cannot read the version from rattlery.json"
            exit 1
          fi
          if [ -n "$REF" ] && [ "${tag#v}" != "$version" ]; then
            echo "tag $REF but rattlery.json says $version. Nothing was published."
            echo "Delete this tag, run rtly bump <version>, commit and push the new tag."
            exit 1
          fi
      - run: rtly toolchain install && echo "$HOME/.rattle/bin" >> "$GITHUB_PATH"
      - run: rtly publish --yes
```

Several packages in one repository? Each package page links to its folder. When you publish a prebuilt `archive`, [name that `folder`](docs/folder.md).

It runs [your tests](docs/tests.md) in CI (`test: true`). It also sets up [your own bazel steps](docs/toolchain.md) with the Rattle toolchain (`toolchain: true`), shows [contract changes on pull requests](docs/contracts.md) (`contracts: true`), opens [weekly package updates](docs/updates.md) as one pull request with a workflow you call, and keeps [a Bazel cache](docs/cache.md) between runs (`cache: false` turns it off).

[All inputs](action.yml), such as `min-proved` and `path` · [Pull request labels](docs/labels.md) · [README badges](docs/badges.md) · [Docs](https://rattlery.dev/publish-actions) · [Why Rattlery](https://rattlery.dev/why) · [Security policy](.github/SECURITY.md)

Licensed under Apache-2.0.
