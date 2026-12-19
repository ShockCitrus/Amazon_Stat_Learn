# Script map: how the R code is organised

The repository has **one flat set of numbered R scripts** in the project root.
The numbering is the execution order; the split between **Part I** and
**Part II** is a *narrative* split, not a directory split. Every script states
its part in the first line of its header comment.

- **Part I — original proposal (confirmatory).** Stages `01`-`06`. This is the
  analysis described in `docs/proposal.pdf`, wired into `run_all.R`.
- **Part II — exploratory reframing.** Stage `07`. This is *not* in the
  proposal and is *not* wired into `run_all.R`; run it separately.
- **Shared preparation.** `merge_datasets.R` is a standalone full-history merge; the numbered stages read the raw purchase and survey files directly.
- **Reporting.** Files under `report/` turn the script outputs into the final
  PDF.

```
merge_datasets.R                 (shared, standalone) full-history item-level merge

01_build_dataset.R               (Part I) one year, customer table, underestimator
        |
        +--> 02_features.R       (Part I) per-order features + factor scores
        |         |
        |         +--> 03_clustering.R   (Part I) k-means profiles
        |         |
        |         +--> 04_classification.R (Part I) logistic / tree / forest
        |         |
        |         +--> 05_regression.R   (Part I) spend per order, overspending
        |
        +--> 06_robustness.R     (Part I) 2021 vs 2022 order-rate check
                                   (needs 01 for both years)

01-03 (2021) + 01 (2022) + item CSVs -> 07_explore.R (Part II) calibration / reporting bias
```

## Shared preparation

| Script | What it does | Main outputs |
|---|---|---|
| `merge_datasets.R` | Left-joins the item-level purchase table with the one-row-per-customer survey on `Survey ResponseID`. Keeps every purchase row. Full history, all years. | `amazon_merged.csv` (local, gitignored) |

It produces a full-history item-level merge for reference/validation; the
numbered stages read `amazon-purchases.csv` and `survey.csv` directly and filter
to the analysis year in stage `01`.

## Part I — the original proposal

These scripts implement the proposal as written. They are the confirmatory
analysis: the questions, variables and models were fixed before looking at the
results.

| Script | Question / method | Inputs | Main outputs |
|---|---|---|---|
| `01_build_dataset.R` | Filter item rows to one calendar year, join the survey, aggregate to one row per customer. Define an **order** as a distinct `Order Date`, compute `orders_per_month`, build the binary `underestimator` (upper bound of the reported range, open `>10` group excluded) and the three subset flags. Also builds shock and substance-use indicators. | `amazon-purchases.csv`, `survey.csv` | `amazon_<year>.csv`, `customers_<year>.csv` |
| `02_features.R` | Build **per-order / per-item** buying-style features so order volume does not leak into the predictors (`avg_spend_per_order`, `items_per_order`, `categories_per_order`, `avg_item_price`, `sd_item_price`, `pct_cheap_items`). Then maximum-likelihood factor analysis with varimax rotation on the standardised features. | `amazon_<year>.csv` | `orders_<year>.csv`, `features_<year>.csv`, `fa_summary_<year>.csv`, `fa_loadings_<year>.csv` |
| `03_clustering.R` | K-means on the six standardised per-order features. Chooses K with an elbow plot and silhouette widths, describes the profiles, and tests whether underestimators concentrate in a low-price / high-variety cluster, overall and in the solo subsets. Bootstrap percentile CIs for the underestimator share per cluster. | `features_<year>.csv`, `customers_<year>.csv` | `clusters_<year>.csv`, `cluster_profiles_<year>.csv`, `cluster_shares_<year>.csv`, `report/figures/elbow_<year>.png`, `silhouette_<year>.png`, `clusters_pca_<year>.png` |
| `04_classification.R` | Classify `underestimator` with (1) a baseline logistic model for household / structural variables and demographics, (2) an extended logistic model adding shocks, substance use and the factor scores, and (3) a decision tree and random forest. One stratified 75/25 train/test split; metrics, ROC and AUC coded by hand. | `customers_<year>.csv`, `features_<year>.csv` | `classification_results_<year>.csv`, `classification_thresholds_<year>.csv`, coefficient CSVs, `report/figures/roc_<year>.png`, `tree_<year>.png`, `rf_importance_<year>.png` |
| `05_regression.R` | Test the overspending hypothesis without leaking volume: regress `avg_spend_per_order` on `underestimator` plus controls, and define `overspending` as the residual after expected spend given income, household size, sharing and reported frequency. Crosses underestimator with negative shocks and logistical changes. Repeats on the solo subsets with cell sizes. | `customers_<year>.csv`, `features_<year>.csv` | `regression_coefs_<year>.csv`, `regression_group_means_<year>.csv`, `report/figures/regression_diagnostics_<year>.png` |
| `06_robustness.R` | Compare 2021 and 2022 customer-level order rates and how the same survey answers classify customers in each year. Order-rate check only; full models are not re-run on 2022. | `customers_2021.csv`, `customers_2022.csv` | `robustness_2022.csv` |

`run_all.R` runs Part I end to end: `01`-`05` for 2021, `01` for 2022, then
`06`. It stops on the first failing stage.

## Part II — the exploratory reframing

| Script | Question / method | Inputs | Main outputs |
|---|---|---|---|
| `07_explore.R` | Why the binary `underestimator` question was too narrow. Compares the reported frequency category with the actual order-rate category (`<5`, `5-10`, `>10` orders/month) and classifies customers as accurate, over-reporting or under-reporting. Models "any misreporting" and the three directions; checks spend/income raw and within a tight 70-120 orders/year window; tests routine-buying features in the same window; reports shock main effects and 2021-2022 change (customers with no 2022 purchases count as 0 orders and \$0 spend). | `customers_2021.csv`, `features_2021.csv`, `clusters_2021.csv`, `amazon_2021.csv`, `amazon_2022.csv`, `survey.csv`, `customers_2022.csv` | `explore_metrics_2021.csv`, `report/figures/explore_*.png` |

This script **does not replace** stages `02`-`05`. It is a separate,
exploratory branch of the analysis: results are reported as exploratory, not
confirmatory.

## Orchestration and reporting

| File | Role |
|---|---|
| `run_all.R` | Runs the Part I pipeline (`01`-`05` for 2021, `01` for 2022, `06`). Does **not** run `07_explore.R`. |
| `report/report.md` | Part I technical report source (stages `01`-`06`). |
| `report/explore.md` | Part II technical report source (stage `07`). |
| `report/final_report.md` | Integrated two-part report source: executive summary, Part I, bridge, Part II, conclusions, appendices. |
| `report/report.pdf` | Final deliverable, built from `final_report.md`. |
| `report/build_pdf.sh` | Rebuilds `report/report.pdf` with pandoc + XeLaTeX. |
| `report/final_report_5p.md` | Condensed five-page report source. |
| `report/report_5p.pdf` | Condensed report, built from `final_report_5p.md`. |
| `report/build_pdf_5p.sh` | Rebuilds `report/report_5p.pdf` with pandoc + XeLaTeX. |
| `report/report_header.tex` | LaTeX header used by the build (graphics and figure sizing, table/listings styling). |
| `tests/*.R` | Lightweight base-R checks (no test framework, no data). `test_helpers.R` pins the D011/D017 definitions and the metric/AUC guards; `test_consistency.R` checks reports, script map, `run_all.R` order, no `data.table`, `write.csv(row.names = FALSE)` and the D032 ggplot2/no-base-graphics figure rule. Run all with `for f in tests/*.R; do Rscript "$f"; done` or `Rscript tests/run_tests.R` (also run in CI). |

## Conventions

- **One numbered script per analysis stage.** Numbering is execution order.
- **Scripts are labelled by part** in their header comment: `Part I (proposal,
  confirmatory)` for `01`-`06`, `Part II (exploratory, not in the original
  proposal)` for `07`.
- **Part I is reproducible with one command** (`Rscript run_all.R`); Part II is
  deliberately separate (`Rscript 07_explore.R`).
- **Generated CSVs are local and gitignored.** Only code, report sources,
  figures and small summaries are committed.
- **R scope** follows the course labs (base R plus the dplyr/ggplot2/model
  constructs used there); necessary I/O and lookup helpers are flagged in one
  short scope line in each script header. `ggplot2` is in scope and is required
  for every pipeline figure, including diagnostics and trees (D032); base
  graphics plotting calls are not used. See `docs/decisions.md` D012, D016 and
  D032.
- **Comments follow the lab scripts** (`Context/Code-20261219`): short inline
  `#` comments and concise `# ====` / `# ----` section dividers, no
  essay-style headers. Feature/model details sit next to the code that uses
  them; this map and `README.md` carry the overview (D022).
