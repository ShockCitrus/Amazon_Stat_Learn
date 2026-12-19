# Handoff — 2026-12-16 — Course-scope refactor

Base code commit: `225ee9c` ("Refactor R scripts into course scope"), on
`diego_explore` and pushed to `origin/diego_explore`. `dev` and `main` were not
touched. This handoff is committed on top of that commit.

## What changed

- `merge_datasets.R` and `01_build_dataset.R` no longer use `data.table`.
  They read with base `read.csv()`, left-join with `match()` into aligned
  columns, and write with `write.csv()`. Runtime stayed acceptable on the full
  files (merge about 18 s, stage 01 about 20 s).
- Stages `02`–`07` were moved toward the course-lab R scope where safe:
  `complete.cases()` -> explicit `is.na` checks, `ave()` -> `cumsum()`,
  `aggregate()`/`tapply()` -> base `split`/`lapply`/`sapply` loops, `cut()` ->
  nested `ifelse()`, `prop.table()` -> table divided by `rowSums()`,
  `as.formula()` -> literal formulas, and dplyr `left_join`/`distinct`/
  `arrange`/`n()`/`.groups` -> `match()`/`unique()`/`order()`/`length()`.
- Silhouette and ROC figures now use the course-lab plotting calls
  (`plot(sil_km3, ...)` and one ROC panel per model), so only their appearance
  changed.
- `docs/decisions.md` D016 records the refactor; D004/D012 historical text
  still mentions the old `data.table` exception, which D016 supersedes.
- `report/final_report.md` scope text and Appendix A code excerpts were
  updated, `report/report.md` scope text was updated, and
  `report/report.pdf` was rebuilt (16 pages).

## Validation

- `Rscript run_all.R` exits 0 (about 67 s); `Rscript 07_explore.R` exits 0
  (about 16 s); every R script parses.
- The 15 generated numerical output CSVs were compared with the previous run:
  identical byte-for-byte, except the `customers_*.csv` files, which were
  compared by value because base `write.csv()` quotes fields and writes `NA`
  strings. The merged item-level CSV was checked row-by-row semantically and is
  unchanged.
- Main results are unchanged: 2021 467,870 item rows, 4,862 customers, 202,424
  orders, 393/4,490 underestimators (8.8%); 2022 442,230 item rows, 4,868
  customers, 194,308 orders, 294/4,491 (6.5%). FA 2 factors (77.5% variance);
  K=3 silhouette 0.477; AUC 0.670 baseline / 0.684 extended / 0.684 tree /
  0.692 random forest; spend-per-order −$5.49 (p = .042); exploratory
  calibration 70.6% accurate / 21.0% over-report / 8.4% under-report.

## Remaining helpers outside the labs (flagged)

`write.csv`, `png`/`dev.off`, `match`, `as.Date`/`format`, `grepl`,
`sprintf`/CLI handling, `state.name`/`state.abb`, `cor(method = "spearman")`,
`confint.default`/`pnorm` for multinomial summaries, `multinom(maxit = 300)`
for convergence, `unclass` for loadings extraction and profile `confint` on
`glm`. These are documented in the script headers and D016.

## Next action

Ask Diego whether to open a PR from `diego_explore` into `dev`, or keep
`diego_prov` and `diego_explore` separate and decide which to present. Do not
merge or push to `dev`/`main` without his confirmation.

## Reproduce

```r
# from the repository root; needs local survey.csv and amazon-purchases.csv
Rscript run_all.R      # Part I
Rscript 07_explore.R   # Part II; needs 01 2021/2022, 02-03 2021, amazon_2021/2022.csv
```

```sh
./report/build_pdf.sh  # needs pandoc + XeLaTeX
```

In this environment system `pandoc` was not on `PATH`; the report was rebuilt
with a temporary pandoc binary via
`PANDOC=/tmp/opencode/pandoc/bin/pandoc ./report/build_pdf.sh`.
