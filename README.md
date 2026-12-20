# action

Install rtly in a GitHub Actions job and optionally publish a Rattle package to Rattlery.
No secret is stored: publishing uses the workflow's OIDC identity.
The full guide is at <https://rattlery.com/publish-actions>.

## Use

A minimal workflow that publishes when you publish a GitHub release:

```yaml
name: Publish
on:
  release:
    types: [published]
permissions:
  contents: read
  id-token: write
jobs:
  publish:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          persist-credentials: false
      # install the Rattle toolchain here, so that antt is on PATH
      - uses: rattlery/action@5a70e5d48e4a54415331b79cd658616b1edd0e7e # v0.1.0
        with:
          publish: true
```

Pin both actions to a full commit SHA and keep the ref in a comment.
Pinning the action fixes the rtly version too, since `version` has a fixed default.

## Inputs

| Input | Default | Meaning |
| --- | --- | --- |
| `version` | `v0.1.1` | rtly version to install, or `latest` |
| `publish` | `false` | Only the exact value `true` runs `rtly publish --yes` after installing |
| `path` | `.` | Directory of the package to publish |

## Toolchain

Publishing needs the Rattle toolchain, with `antt` on PATH before the action step.
The action does not install it.
Add a step of your own before the action: the guide shows one that installs a pinned community bundle, or build Rattle from source.
Without `antt` the job fails with exit code 5.

## Rules

- Events: the hub accepts `push` (such as a tag push), `release` and `workflow_dispatch`. Any other event, `pull_request` included, is refused.
- Names: the repository owner must be the package owner. A repository in `stdx` publishes `stdx/<name>`, and `name` in `rattlery.json` must match.
- The first publish binds the package to that repository. Other repositories are refused after that.
- The repository needs a `rattlery.json` at the package root.
- Use an x86-64 Linux runner such as `ubuntu-latest`.
- The installer checks the rtly archive against the release's checksums.txt before it unpacks anything.

## Failures

The job fails with the exit code of `rtly publish`.

| Exit | Meaning |
| --- | --- |
| 1 | Refused: wrong event, wrong owner, another repository's package, a version already used, or an invalid `rattlery.json` |
| 2 | Bad usage |
| 3 | Verification failed |
| 4 | The hub could not be reached, or it had a problem |
| 5 | Publishing is not possible here: no `antt` on PATH, or not x86-64 Linux |

A missing `id-token: write` permission means no OIDC token can be requested, and the publish fails.

## Licence

Apache-2.0.
