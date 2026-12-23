# Pull request labels

With `prove: true`, the step has the outputs `proved`, `total` and `label`. To label pull requests, give the job `pull-requests: write`, give the step `id: proofs` and add this step. Forks get a read-only token, so it skips them:

```yaml
- if: always() && steps.proofs.outputs.label && github.event.pull_request.head.repo.full_name == github.repository
  env:
    GH_TOKEN: ${{ github.token }}
    LABEL: ${{ steps.proofs.outputs.label }}
    LABELS: repos/${{ github.repository }}/issues/${{ github.event.number }}/labels
  run: |
    gh api "$LABELS" --jq '.[].name | select(startswith("proofs: "))' |
      while read -r old; do gh api -X DELETE "$LABELS/${old// /%20}" --silent; done
    gh api "$LABELS" -f "labels[]=$LABEL" --silent
```
