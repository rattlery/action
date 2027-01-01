# action

The GitHub Action that publishes a Rattle package from CI without a secret. A composite action: it downloads rtly from its GitHub release, verifies checksums.txt with its build attestation and the archive against checksums.txt, and optionally proves the package or runs `rtly publish`. On a pull request it can report contract changes. On a schedule it can update packages and open a pull request.

## Where things are

- action.yml: the action.
- docs/: the cache, your own bazel steps, contract changes, package updates, pull request labels and README badges, linked from the README.
- .github/workflows/update.yml: the reusable workflow users call for package updates.
- scripts/: the shell behind the steps, each with a test in tests/.
- .config/: shared lint configs, copied verbatim from the org's shared set.
- .github/workflows/ci.yml: runs the gate.

## Commands

- make gate: actionlint, zizmor --pedantic, yamllint, markdownlint and typos.

## Hard rules

- Everything here is public: no local paths, no private repo names, no private terms.
- Commit subjects are Conventional Commits.
- Never skip a hook and never point git at another hooks folder.
- Workflow actions are pinned to a full SHA, permissions are read-only, persist-credentials is false. The one job that writes is the publish job of update.yml, which runs no package code.
- Inputs reach shell steps only through env, never interpolated.
- Signatures Rattlery controls are hybrid Ed25519 plus ML-DSA-65, valid only when both halves verify. Key exchange is X25519 plus ML-KEM-768. Never add a classical-only path. Sigstore keyless is fixed by Sigstore, and the hub adds its hybrid countersignature on top.
- The install step relies on the release assets `rtly_OS_ARCH.tar.gz` and `checksums.txt`, and on `rtly publish` reading the workflow's OIDC token. With `toolchain: true` it also passes `--bazelrc` to `rtly toolchain install`. For updates it runs `rtly update --latest`, `rtly list --json` and `rtly diff <name> <old> <new> --json`. With `prove: true` and an rtly whose `check` has `--report`, it runs `rtly check --proofs --report`. The action sets no other rtly flags.
