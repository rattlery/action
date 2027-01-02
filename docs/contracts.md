# Contract changes on pull requests

The job summary and one comment per package name the package and the commit. They list what got weaker, stronger, new or gone against the base branch. They also list changed contract texts to check, and dependency updates that change a contract.

The comment needs the line `pull-requests: write` under `permissions`. Without it the summary still has the report. If a later push cannot be compared, the comment says so. The comparison fails the job only with `fail_on_weaker = true` in `rtly.toml`, when a contract got weaker or lost its proof. Pull requests from forks get the summary only.

```yaml
on: {pull_request: {}, push: {branches: [main]}}
permissions: {contents: read, pull-requests: write}
jobs:
  contracts:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with: {persist-credentials: false, fetch-depth: 0}
      - uses: rattlery/action@420594c195ec0554fd863d02d08b05bda5af9c86 # v0.11.0
        with:
          prove: true
          contracts: true
```
