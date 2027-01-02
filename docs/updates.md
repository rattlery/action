# Keep your packages up to date

Commit `rtly.lock` first. Save this as `.github/workflows/rtly-update.yml`. Once a week, and when you run it by hand, it runs `rtly update --latest`. When a version changed it opens one pull request, or updates the one already open. The pull request starts with the result of the proof check. A table then gives each package's old and new version, whether its contracts got weaker or stronger, and a link to the compare page. The changed contracts follow. Nothing merges it for you.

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
    uses: rattlery/action/.github/workflows/update.yml@420594c195ec0554fd863d02d08b05bda5af9c86 # v0.11.0
```

The build job needs about 16 GB of memory, so in a private repository, where GitHub's standard runner has 8 GB, name a larger runner of yours with `with: {runner: my-16gb-runner}` under `uses`.

In your repository, turn on "Allow GitHub Actions to create and approve pull requests" under Settings, Actions, General. An organisation may have to allow it first. Then run the workflow once by hand to check it.

`--latest` takes the newest version of every package, past the ranges and pins in `rtly.toml`, and rewrites them. There is no waiting period.

New package code runs unattended and can read your repository, which matters for a private one. A hostile version can fake the proof result, so your own CI is the check.

When a GitHub-hosted runner is short of disk for the proof check, the workflow removes preinstalled tools such as the Android SDK from it. `with: {free-disk: "false"}` keeps them.

If the proof check runs out of disk or memory, or a download fails, the pull request says the proofs were not checked, not that they failed. If GitHub stops the whole build job, most often because the runner ran out of memory, no pull request is opened or updated. Only the run fails.

The new packages build in a job that can only read. A second job, which runs none of their code, opens the pull request. The proof result comes from the first job. Run the workflow on the default branch only.

- With `fail_on_weaker = true` in `rtly.toml`, a run that would weaken a contract fails and opens or updates no pull request. Each weekly run fails the same way until a newer release no longer weakens it, or you run `rtly update --latest` on your own machine and commit the result.
- A branch with your own commit on it is left alone.
- A pull request you close is not opened again for the same versions.
- Your pull request workflows wait until someone with write access selects "Approve workflows to run".
- If the branch holds your own commit, delete the branch to get new updates.
- GitHub pauses schedules in a public repository after 60 days without activity.
- For a package below the root, add `with: {path: the/folder}` under `uses`.
