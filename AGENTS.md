# action

The GitHub Action that publishes a Rattle package from CI without a secret. A composite action: it installs a pinned rtly release, verifies its checksum and runs `rtly publish`.

## Where things are

- action.yml: the action.
- .config/: shared lint configs, copied verbatim from the org's shared set.
- .github/workflows/ci.yml: runs the gate.

## Commands

- make gate: actionlint, zizmor --pedantic, yamllint, markdownlint and typos.
- `make hooks TERMS=PATH`: install the git hooks.

## Hard rules

- Everything here is public: no local paths, no private repo names, no private terms.
- Commit subjects are Conventional Commits.
- Never skip a hook and never point git at another hooks folder.
- Workflow actions are pinned to a full SHA, permissions are read-only, persist-credentials is false.
- Inputs reach shell steps only through env, never interpolated.
- Signatures Rattlery controls are hybrid Ed25519 plus ML-DSA-65, valid only when both halves verify. Key exchange is X25519 plus ML-KEM-768. Never add a classical-only path. Sigstore keyless is fixed by Sigstore, and the hub adds its hybrid countersignature on top.
- The release interface: checksums.txt and checksums.txt.sig (hybrid signature), checked by `rtly verify-release --checksums FILE --signature FILE`.
- The rtly publish interface: `rtly publish --path DIR --github-output FILE` writes name, version and hash as `name=value` lines.
