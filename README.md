# Kosmos Actions

Reusable Actions for Kosmos repositories. Currently one:

## `required-labels`

Fail a pull request unless it carries the required labels. It reads the pull
request's labels from the event payload, so it needs no API token and behaves the
same on GitHub Actions and Gitea Actions.

### Inputs

| Input       | Description                                                                                                        | Default |
| ----------- | ------------------------------------------------------------------------------------------------------------------ | ------- |
| `labels`    | Required labels, one per line or comma-separated. Each entry is a regular expression when `use-regex` is `true`.     | `""`    |
| `mode`      | `any` (at least one), `all`, or `exactly`.                                                                          | `any`   |
| `count`     | Number of matches required when `mode` is `exactly`.                                                                | `1`     |
| `use-regex` | Treat each entry in `labels` as a regular expression.                                                               | `false` |
| `message`   | Extra text appended to the failure output.                                                                          | `""`    |

Outputs: `labels` — the required entries that matched, comma-separated.

An empty `labels` input, or the literal `disabled`, makes the check pass. Matching
is case-insensitive. Anchor regexes (`^...$`) when you need an exact match.

### Gitea (org-wide, recommended)

This repository is registered as a **scoped workflow source** for the `kosmos`
org. `.gitea/scoped_workflows/required-labels.yaml` then runs on every org
repository and, once marked **required**, gates merges.

Configuration is done with Actions variables (org default, per-repo override):

- `REQUIRED_PR_LABELS` — the required labels/regexes. Org default:
  `^kredits-[0-9]$`.
- `REQUIRED_PR_LABELS_MODE` — `any`, `all`, or `exactly`. Default `any`.

A repository opts out by setting `REQUIRED_PR_LABELS` to `disabled`.

### GitHub (per-repo)

```yaml
name: Required labels
on:
  pull_request:
    types: [opened, reopened, labeled, unlabeled, synchronize, edited]
jobs:
  required-labels:
    name: Required labels
    runs-on: ubuntu-latest
    steps:
      - uses: 67P/actions/required-labels@v1
        with:
          labels: '^kredits-[0-9]$'
          use-regex: "true"
          mode: any
```

Then require the `Required labels / required-labels` check in the repository's
branch protection or ruleset.

## Development

```bash
bash test/run-tests.sh
```

`kosmos/actions` (Gitea) is canonical; `67P/actions` (GitHub) is a mirror. Tag a
release on both so `@v1` resolves.
