# Tests

`test: true` runs `rtly test` in `path` on your runner: your package's tests and proofs. With rtly 0.22.0 or newer, a package with `.devcontainer/rtly/devcontainer.json` has its tests run in that environment, and the job summary says when they did not. A failed setup command, test or proof fails the job. Exit code 7 means the tests could not run.

Give it a job of its own with `contents: read`, as below, and never run it on `pull_request_target`: setup commands and tests are code, and in a job that also publishes a failed test stops the publish. They get only a short list of the runner's variables, so your workflow's `env` does not reach them. The job needs no secret, so it works on pull requests from forks.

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

Proofs need about 16 GB of memory, which GitHub's standard runner has in public repositories but not in private ones (8 GB), so there set `runs-on` to a larger runner of yours. Tests are your own check: a job of their own does not hold up publishing, and Rattlery shows nothing of them.
