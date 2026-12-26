# Keep your packages up to date

Save this as `.github/workflows/rtly-update.yml`. Once a week, and when you run it by hand, it runs `rtly update --latest`. When a version changed it opens one pull request, or updates the one already open. The pull request starts with the result of the proof check, then lists old and new versions and changed contracts. Nothing merges it for you.

```yaml
name: rtly update
on:
  schedule:
    # GitHub pauses schedules in a public repository after 60 days without activity.
    - cron: 23 5 * * 1
  workflow_dispatch:
permissions: {}
jobs:
  update:
    permissions:
      contents: write # pushes the update branch
      pull-requests: write # opens the pull request
    uses: rattlery/action/.github/workflows/update.yml@v0.7.0
```

In your repository, turn on "Allow GitHub Actions to create and approve pull requests" under Settings, Actions, General. An organisation may have to allow it first.

The new packages build in a job that can only read. A second job, which runs none of their code, opens the pull request. The proof result comes from the first job.

- A branch with your own commit on it is left alone.
- A pull request you close is not opened again for the same versions.
- Your other workflows do not start on the pull request, so close and reopen it to run them.
- GitHub pauses schedules in a public repository after 60 days without activity.
- For a package below the root, add `with: {path: the/folder}` under `uses`.
