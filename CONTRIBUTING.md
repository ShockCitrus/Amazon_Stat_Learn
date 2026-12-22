# Contributing

## Branch model

```
main        ← stable / deliverable, tagged at milestones
 └─ dev     ← integration branch, always runnable
     ├─ feature/...
     ├─ analysis/...
     └─ fix/...
```

- **Never push directly to `main` or `dev`.** Both require a pull request.
- **Start every branch from `dev`**, e.g. `git switch dev && git pull && git switch -c feature/customer-aggregates`.
- **Open the PR into `dev`.** Keep it focused on one task; squash-merge and delete the branch.
- **`dev` → `main`** only at milestones (completed analysis stage, report), using a merge commit, then tag `main` (`v0.2-dataset`, `v0.3-clustering`, ...).
- If `main` gets a hotfix, merge `main` back into `dev` immediately so they do not drift.

## Branch names

| Prefix | Use | Example |
|---|---|---|
| `feature/` | new pipeline step or script | `feature/2021-aggregation` |
| `analysis/` | modelling / exploratory work | `analysis/kmeans-profiles` |
| `fix/` | corrections | `fix/quantity-types` |
| `docs/` | README, comments | `docs/data-dictionary` |

## Pull requests

- At least one review from another team member.
- `dev` must stay runnable: the changed scripts execute end to end on the local data.
- No CSV or generated data in the diff — only code.
- Fill in the PR template, including how you checked the change.

## R conventions

- One numbered script per stage (`01_build_dataset.R`, `02_features.R`, `03_clustering.R`, `04_classification.R`, `05_regression.R`, `06_robustness.R`); stages source earlier scripts when their objects are not already in memory. Avoid several people editing one large file.
- Use base `read.csv()` or `readr::read_csv()` for these files. **Do not use `data.table::fread`**: in the tested version (1.18.6.1) it fails to unescape doubled quotes inside quoted fields and strips trailing whitespace, corrupting product titles.
- Set a seed for anything stochastic (`set.seed(...)`).
- Keep row-level source data out of git; commit only code and small, derived summaries if needed.
- Commit messages: imperative mood, one-line summary, e.g. `Add 2021 customer-level aggregation`.

## Setup

```r
# from the repository root
install.packages(c("ggplot2", "cluster", "data.table"))
Rscript 01_build_dataset.R   # needs survey.csv and amazon-purchases.csv locally
```

Scripts assume the repository root as the working directory. Data files and
generated outputs are ignored by git; see `README.md` for provenance and the
full command list.
