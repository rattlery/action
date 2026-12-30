# Contract changes on pull requests

The job summary and one comment per package name the package and the commit. They list what got weaker, stronger, new or gone against the base branch. They also list changed contract texts to check, and dependency updates that change a contract.

The comment needs the line `pull-requests: write` under `permissions`. Without it the summary still has the report. If a later push cannot be compared, the comment says so. The comparison fails the job only with `fail_on_weaker = true` in `rtly.toml`, when a contract got weaker or lost its proof. Pull requests from forks get the summary only.

```yaml
on: pull_request
permissions: {contents: read, pull-requests: write}
jobs:
  contracts:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
      - uses: rattlery/action@39d8b29c5ab4f343a8a4f46b0abbf3098095cd71 # v0.10.0
        with:
          prove: true
          contracts: true
```
