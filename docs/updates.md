# Keep your packages up to date

Save this as `.github/workflows/rtly-update.yml`. Once a week, and when you run it by hand, it runs `rtly update --latest`. When something changed it opens one pull request, or updates the one already open. The pull request lists old and new versions, changed contracts and the result of the proof check. A failed proof check is said at the top. Nothing merges it for you.

```yaml
name: rtly update
on:
  schedule:
    # GitHub pauses schedules in a public repository after 60 days without activity.
    - cron: 23 5 * * 1
  workflow_dispatch:
permissions: {}
concurrency:
  group: rtly-update
  cancel-in-progress: false
jobs:
  update:
    name: update
    runs-on: ubuntu-latest
    permissions:
      contents: write # pushes the update branch
      pull-requests: write # opens the pull request
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          persist-credentials: false
      - uses: rattlery/action@v0.7.0
        with:
          update: true
```

In your repository, turn on "Allow GitHub Actions to create and approve pull requests" under Settings, Actions, General. An organisation may have to allow it first.

Your other workflows do not start on this pull request, so close and reopen it to run them. A branch with your own commit on top is left alone. GitHub pauses schedules in a public repository after 60 days without activity. For a package below the root, add `path` and give each workflow its own concurrency group.
