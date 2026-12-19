# Agent guide — Amazon_Stat_Learn

## Purpose and current pipeline

Statistical learning project on why **actual** Amazon order frequency (from
transaction data) differs from **self-reported** frequency (`Q-amazon-use-how-oft`).
Main analysis year is 2021 (one year per customer), with 2022 as a robustness
check. Full proposal: `docs/proposal.pdf`.

| Stage | Script | Status |
|---|---|---|
| Full-history item-level merge | `merge_datasets.R` | done |
| Filter to one year, join survey, customer aggregation, `underestimator`, subsets | `01_build_dataset.R` | done |
| Per-order features and factor analysis | `02_features.R` | done |
| K-means buying-style profiles | `03_clustering.R` | done |
| Classification for `underestimator` | `04_classification.R` | done |
| Regression for spend per order / overspending | `05_regression.R` | done |
| 2022 order-rate robustness check | `06_robustness.R` | done |
| Exploratory calibration / reporting-bias analysis (Part II, separate) | `07_explore.R` | done |
| Integrated two-part report | `report/final_report.md` → `report/report.pdf` | done |
| Condensed five-page report | `report/final_report_5p.md` → `report/report_5p.pdf` | done |

`run_all.R` runs Part I (`01`-`05` for 2021, `01` for 2022, then `06`).
`README.md` has the data description and research question; `CONTRIBUTING.md`
and `docs/team-workflow.md` have workflow details; `docs/script-map.md` maps
every script to its inputs, outputs and Part I/Part II role.

## Key commands

```r
# from the repository root; requires local survey.csv and amazon-purchases.csv
Rscript merge_datasets.R        # -> amazon_merged.csv (full history, item level)
Rscript run_all.R               # Part I: 01-05 for 2021, 01 for 2022, then 06
Rscript 07_explore.R            # Part II: needs 01 2021/2022, 02-03 2021, amazon_2021/2022.csv

# individual stages
Rscript 01_build_dataset.R      # -> amazon_2021.csv, customers_2021.csv
Rscript 01_build_dataset.R 2022 # robustness year -> amazon_2022.csv, customers_2022.csv
```

```sh
./report/build_pdf.sh           # rebuild report/report.pdf (pandoc + XeLaTeX)
./report/build_pdf_5p.sh        # rebuild report/report_5p.pdf (pandoc + XeLaTeX)
```

Input data and generated CSVs are local only and gitignored.

## Non-negotiables

- Read CSVs with base `read.csv()` or `readr::read_csv()`. **Never use
  `data.table::fread()`**: in the tested version (1.18.6.1) it corrupts quoted
  product titles (fails to unescape doubled quotes, strips trailing whitespace).
- Keep analysis code in the course-lab R scope (base R plus the dplyr/ggplot2/
  modelling constructs used in the labs). **No `data.table` in the pipeline**
  (D016); joins use base `match()` and outputs use `write.csv()`. Necessary
  helpers outside the labs are flagged in each script header and in
  `docs/decisions.md` (D012, D016).
- **Figures: all pipeline figures use `ggplot2`** (in lab scope, no scope flag
  needed), including diagnostics and trees; do not use base-graphics plotting
  calls. Prepare plot data as data frames and draw with geoms/facets. Save with
  `png()` + `print()` + `dev.off()` into `report/figures/`, never `ggsave`.
  See D032.
- Never commit CSV or generated data to git — code only (small derived
  summaries only if truly needed).
- One numbered script per analysis stage; set `set.seed(...)` for anything
  stochastic.
- Never push directly to `main` or `dev`. Branch from `dev`, open a PR into
  `dev` using the template, wait for CI checks to pass, squash-merge and delete
  the branch. `dev` → `main` only at milestones via merge commit, then tag.
  Branch protection is unavailable on this free private repo, so this is
  convention, not enforced. Teammates manage their own GitHub accounts,
  reviews and invitations — do not act on their behalf.
- Commit messages: imperative mood, one-line summary.

## Project memory

- **Before substantive work**, read `.opencode/local/state.md` if it exists
  (personal/local, gitignored) and the relevant docs (`README.md`,
  `CONTRIBUTING.md`, `docs/decisions.md`, `docs/proposal.pdf`).
- **Durable decisions** (why we chose X) go in `docs/decisions.md` — append-only,
  committed with the related change.
- **Transient/personal progress** (where we are, next action, open questions)
  stays in `.opencode/local/state.md` — never commit it.
- **Session handoffs** that are useful to the team go in `docs/handoffs/`
  (committed). Latest: `docs/handoffs/2026-12-16-course-scope-refactor.md`
  summarises the course-scope refactor, its validation and the next decision.
- The `resume` skill reconstructs context at session start. **When the user says
  "checkpoint", run the `checkpoint` procedure**: update `state.md` and record
  any durable decisions, at a natural stopping point.
- **Course reference notes** live in `docs/course/` (index:
  `docs/course/README.md`): course-lab R coding conventions, statistical
  learning concepts from Ch2–Ch5, and worked example projects/lab case studies
  (airline satisfaction, churn case study, penguins, wine, iris). The
  `course-notes` skill loads them, and the global `r-course-scope` skill
  remains the exact "is this construct in the course labs?" index. Raw
  `Context/` materials stay local and are not committed.
