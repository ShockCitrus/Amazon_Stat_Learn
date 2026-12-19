# Handoff — 2026-12-19 review rewrite (consistency pass)

Short summary of the maintainability/consistency work in the 2026-12-19 review
rewrite. Earlier handoff: `2026-12-16-course-scope-refactor.md`.

## What changed

- **Script comments (D022).** Headers and inline comments of
  `merge_datasets.R`, `01`-`07` and `run_all.R` now follow
  `Context/Code-20261219/`: line 2 keeps the D015 part label, then one purpose
  line, one `Usage:` line and one scope line. Definitions moved next to their
  code (feature list, K choice, D011 rule). Code, seeds and outputs unchanged.
- **Input guards.** `04`-`07` now stop on stale/duplicated/unparseable inputs
  instead of silently shrinking tables, and `tests/` gained a drift guard
  (D030).
- **`02_features.R` plumbing.** Removed the unused `customers_path` argument and
  its validation-only existence checks; usage is now
  `Rscript 02_features.R [year] [items.csv] [orders.csv] [features.csv]`.
  Verified in a temp dir: `orders_2021.csv`, `features_2021.csv`,
  `fa_summary_2021.csv`, `fa_loadings_2021.csv` are byte-identical.
- **Docs/reports.** `docs/script-map.md` (02 inputs, `report_header.tex`,
  comment convention), `report/explore.md` (no branch claim, `survey.csv`
  prerequisite), `report/final_report.md` Appendix B (`run_all.R` wording,
  `build_pdf_5p.sh`), `report/final_report_5p.md` (run order),
  `README.md` (subsets wording, `survey.csv`, tests runner, two file sizes) and
  `docs/course/coding-conventions.md` (package lists no longer self-contradict).
- **Decisions.** Added D022-D030 (comment style, D004/D012 `data.table` void,
  Part II no longer local-only, CI hardening, `tests/`, report-consistency
  corrections, small-cell caveat, plumbing/guards/drift detection).

## Verification

- `Rscript -e "parse(file=...)"` on every edited script: OK.
- `Rscript tests/run_tests.R`: all pass.
- `bash -n report/build_pdf.sh report/build_pdf_5p.sh`: OK.
- `02_features.R` re-run in `/tmp` (hard-linked input): outputs identical.

## Open decisions (not changed here)

- **Factor preprocessing before split.** Features are scaled/fitted on the full
  complete-case sample before the 75/25 split; a strict train-only pipeline
  would change every Part I number (decision-needed).
- **Split order dependence.** The stratified split order depends on `dat` row
  order; a change in upstream row order changes the test set.
- **Zero-order cohort.** 165 survey respondents with no 2021 orders are absent
  from `customers_2021.csv`; including them would strengthen over-reporting.
- **Midpoint assumptions.** Reported-range midpoints (2.5 / 7.5 / 12.5) and
  income midpoints are assumptions used only in Part II summaries.
- **Income reference in stage 04.** Kept at the original alphabetical order
  (`$100,000 - $149,999` reference) to preserve the shipped forest results
  (D027); changing it needs a committed re-run.
- **PDF rebuild.** Rebuild after any report edit with `./report/build_pdf.sh`
  and `./report/build_pdf_5p.sh`; both PDFs in this change set are rebuilt from
  the revised sources.
