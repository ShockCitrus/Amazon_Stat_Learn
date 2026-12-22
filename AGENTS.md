# Agent guide — Amazon_Stat_Learn

## Purpose and current pipeline

Statistical learning project on why **actual** Amazon order frequency (from
transaction data) differs from **self-reported** frequency (`Q-amazon-use-how-oft`).
Main analysis year is 2021 (one year per customer), with 2022 as a robustness
check. Full proposal: `docs/proposal.pdf`.

| Stage | Script | Status |
|---|---|---|
| Full-history item-level merge | `merge_datasets.R` | done |
| Filter one year, join survey, customer aggregation, `underestimator`, subsets | `01_build_dataset.R` | done |
| Per-order features and factor analysis | `02_features.R` | done |
| K-means buying-style profiles | `03_clustering.R` | done |
| Logistic regression for `underestimator` (baseline vs extended) | `04_classification.R` | done |
| Spend-per-order regression (full sample and solo-account) | `05_regression.R` | done |
| 2022 order-rate descriptive check | `06_robustness.R` | done |

`README.md` has the data description and research question; `CONTRIBUTING.md`
and `docs/team-workflow.md` have workflow details.

## Key commands

```r
# from the repository root; requires local survey.csv and amazon-purchases.csv
Rscript merge_datasets.R        # -> amazon_merged.csv (full history, item level)
Rscript 01_build_dataset.R      # -> amazon_2021.csv, customers_2021.csv (default year 2021)
Rscript 02_features.R           # -> orders_2021.csv, features_2021.csv
Rscript 03_clustering.R         # -> clusters_2021.csv, cluster_profiles_2021.csv, cluster_shares_2021.csv
Rscript 04_classification.R     # logistic results -> classification_results_2021.csv, classification_thresholds_2021.csv, logit_*_or_2021.csv
Rscript 05_regression.R         # -> regression_coefs_2021.csv
Rscript 01_build_dataset.R 2022 # robustness year -> amazon_2022.csv, customers_2022.csv
Rscript 06_robustness.R         # 2022 descriptive check -> robustness_2022.csv, robustness_transitions_2022.csv
```

Required packages: `ggplot2` (plots), `cluster` (silhouette, `03`) and
`data.table` (`merge_datasets.R` join/write only; never `fread`).

Input data and generated CSVs are local only and gitignored.

## Non-negotiables

- Read CSVs with base `read.csv()` or `readr::read_csv()`. **Never use
  `data.table::fread()`**: in the tested version (1.18.6.1) it corrupts quoted
  product titles (fails to unescape doubled quotes, strips trailing whitespace).
- Never commit CSV or generated data to git — code only (small derived
  summaries only if truly needed).
- One numbered script per analysis stage; set `set.seed(...)` for anything
  stochastic.
- Never push directly to `main` or `dev`. Branch from `dev`, open a PR into
  `dev` using the template, wait for CI checks to pass, get `@ShockCitrus`
  approval, squash-merge and delete the branch. `dev` → `main` only at
  milestones via merge commit, then tag. The `protect-main-dev` ruleset on the
  (now public) repo enforces this: no direct pushes or force-pushes, the
  `checks` status check and one approving review from the code owner in
  `.github/CODEOWNERS` (`@ShockCitrus`) are required; repository admins can
  bypass in an emergency. Teammates manage their own GitHub accounts, reviews
  and invitations — do not act on their behalf.
- Commit messages: imperative mood, one-line summary.

## Project memory

- **Before substantive work**, read `.opencode/local/state.md` if it exists
  (personal/local, gitignored) and the relevant docs (`README.md`,
  `CONTRIBUTING.md`, `docs/decisions.md`, `docs/proposal.pdf`).
- **Durable decisions** (why we chose X) go in `docs/decisions.md` — append-only,
  committed with the related change.
- **Transient/personal progress** (where we are, next action, open questions)
  stays in `.opencode/local/state.md` — never commit it.
- The `resume` skill reconstructs context at session start. **When the user says
  "checkpoint", run the `checkpoint` procedure**: update `state.md` and record
  any durable decisions, at a natural stopping point.
