# action

Install rtly in a GitHub Actions job and optionally publish a Rattle package to Rattlery.
No secret is stored: publishing uses the workflow's OIDC identity.

## Use

```yaml
permissions:
  contents: read
  id-token: write

steps:
  - uses: actions/checkout@<full SHA>
    with:
      persist-credentials: false
  - uses: rattlery/action@v1
    with:
      publish: true
```

## Inputs

| Input | Default | Meaning |
| --- | --- | --- |
| `version` | `latest` | rtly version to install, for example `1.0.0` |
| `publish` | `false` | Run `rtly publish` after installing |

## Permissions

Publishing needs `id-token: write` on the job.
Without it the workflow cannot get an OIDC token and `rtly publish` fails.
Installing alone needs nothing beyond `contents: read`.

The install checks the SHA-256 of the download against the release's checksums before it runs anything.
Building and publishing need an x86-64 Linux runner.

## Licence

Apache-2.0.
