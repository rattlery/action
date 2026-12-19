# action

Publish a Rattle package to Rattlery from GitHub Actions without a stored secret.

The action installs a pinned release of rtly, checks its SHA-256 checksum and the release's hybrid signature, then runs `rtly publish`.
The package is signed keylessly with the workflow's OIDC identity through Sigstore, so no token or key is stored.
Rattlery's own signatures are post-quantum hybrid, Ed25519 plus ML-DSA-65, valid only when both halves verify.
The hub adds its hybrid countersignature to every upload, on top of Sigstore's ECDSA P-256 signature.

## Use

```yaml
permissions:
  contents: read
  id-token: write

steps:
  - uses: actions/checkout@<full SHA>
    with:
      persist-credentials: false
  - uses: rattlery/action@v1.0.0
    with:
      rtly-version: 1.0.0
```

Pin the action to a full commit SHA to make the reference immutable:

```yaml
  - uses: rattlery/action@<40-character commit SHA> # v1.0.0
```

## Inputs

| Input | Default | Meaning |
| --- | --- | --- |
| `path` | `.` | Directory of the package |
| `rtly-version` | required | rtly release to install, for example `1.0.0` |

## Outputs

`name`, `version` and `hash` of the published package.

## Permissions

The job needs `id-token: write` to request the OIDC token and `contents: read` to read the package.
Runs on x86-64 Linux runners only.

## Licence

Apache-2.0.
