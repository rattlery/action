# Tests

`test: true` runs `rtly test` in `path` on your runner: your package's tests and proofs. With rtly 0.22.0 or newer, a package with `.devcontainer/rtly/devcontainer.json` has its tests run in that environment. A failed test or proof fails the job. Exit code 7 means the tests could not run. The job needs no secret, so it works on pull requests from forks.

```yaml
on: {pull_request: {}, push: {branches: [main]}}
permissions: {contents: read}
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with: {persist-credentials: false}
      - uses: rattlery/action@v0.10.0
        with: {test: true}
```

Proofs need about 16 GB of memory, which GitHub's standard runner has in public repositories but not in private ones (8 GB), so there set `runs-on` to a larger runner of yours. Tests are your own check: publishing does not wait for them, and Rattlery shows nothing of them.
