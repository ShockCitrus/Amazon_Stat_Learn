# Decisions

Durable project decisions, append-only. Add a new numbered entry; do not rewrite
old ones (if a decision changes, add a superseding entry and reference the old
ID). Transient session progress belongs in `.opencode/local/state.md`, not here.

## D001 — Project implementation language is R

R is the analysis language for the project. Existing Python helper scripts for
merging/validation are kept local only and ignored by git (`*.py`).

## D002 — No CSV or generated data in git

Row-level data files (source and generated CSVs) are large or regenerable and
are excluded via `.gitignore` (`*.csv`). Committed content is code (and small
derived summaries only if needed). CI fails a PR that adds a `.csv` file.

*Why:* repository size, privacy, reproducibility from scripts on local inputs.

## D003 — Branch model, PRs and CI

- `main` = stable/deliverable, tagged at milestones; `dev` = integration,
  always runnable.
- Short-lived branches from `dev`: `feature/`, `analysis/`, `fix/`, `docs/`.
- PRs into `dev`, CI must pass, squash-merge and delete branch.
- `dev` → `main` only at milestones via merge commit, then tag.
- CI (`.github/workflows/checks.yml`) checks PR diffs for CSVs and that R
  scripts parse.
- GitHub branch protection is unavailable on the free private repo (403:
  "Upgrade to GitHub Pro or make this repository public to enable this
  feature"), so the rules are convention, not enforced; do not retry enabling it.

## D004 — Avoid `data.table::fread` for CSV reading

`data.table::fread` in the tested version (1.18.6.1) does not unescape doubled
quotes inside quoted fields and strips trailing whitespace, corrupting product
titles. Use base `read.csv()` (or `readr::read_csv()`). `01_build_dataset.R`
reads with `read.csv(colClasses = "character", na.strings = character(0),
check.names = FALSE, comment.char = "", encoding = "UTF-8")` and only uses
`data.table` for joining/writing.

## D005 — Analysis year 2021, with 2022 robustness check

The proposal chooses 2021 ("new online buying paradigm post-COVID19") and one
analysis year per customer, with a 2022 robustness check on order rates /
survey timing. 2021 covers 467,870 item rows and 4,862 customers (96.7%);
2022 has 442,230 rows / 4,868 customers. Life changes from the survey are
treated as 2021 events.

## D006 — Build the 2021 dataset in a new script, not by editing `merge_datasets.R`

`merge_datasets.R` remains the full-history item-level merge.
`01_build_dataset.R [year] [purchases.csv] [survey.csv] [output.csv]` filters
to the chosen year and joins survey answers; customer-level aggregation,
`underestimator` and analysis subsets are added there next.

## D007 — Survey has no timestamp

The survey contains no timestamp, so we cannot check when a respondent
answered the survey relative to their 2021 purchases; the analysis proceeds
without that check (document as a limitation rather than attempting it).

## D008 — Project memory layout for agents

- `AGENTS.md` (committed, shared, teammate-safe): purpose/pipeline, key
  commands, non-negotiables, workflow, memory rules.
- `docs/decisions.md` (committed, append-only): durable decisions and why.
- `.opencode/local/state.md` (personal/local, gitignored via
  `.opencode/local/`): current objective, verified vs unverified progress, exact
  next action, blockers/open questions, relevant files/commands.
- `.opencode/skills/resume/` and `.opencode/skills/checkpoint/` (committed,
  shared): procedures for reconstructing context and for updating state /
  recording decisions at a natural stopping point.
- Update state only at natural stopping points or explicit "checkpoint"
  requests, not after every turn.

*Why:* keeps durable shared knowledge in git while transient per-person
progress stays local, so a fresh session can resume from state + docs.

## D009 — Global R course scope skill is personal and outside the repo

Diego's global skill `~/.config/opencode/skills/r-course-scope/` encodes R
constructs/conventions from supplied course material only. Raw course files
(HTML handouts, slides, etc.) are stored in
`~/.local/share/opencode/r-course-scope/materials/` with a manifest, never in
this repository or in the skill body. Depth labels are provisional until
confirmed; ambiguities (course identity, week order, lecture vs lab) are
flagged for Diego rather than guessed.

## D010 — Course scope skill is the lab code only; theory is out of scope

Diego confirmed (2026-12-15) that the three supplied handouts are the code of
the course labs and that R is used nowhere outside the labs. The global
`r-course-scope` skill therefore records only exact R constructs, packages,
conventions, and gaps from the supplied lab files; statistical theory (PCA,
factor analysis, regression, …) is not documented there because Diego already
knows it. Depth labels ("provisional / lecture unconfirmed") and week-number
ambiguities are dropped — all recorded constructs are simply "seen in the
supplied lab code". More lab files can be added to the local materials folder
and `references/` if supplied later.

## D011 — `underestimator` definition and analysis subsets

- An order is one distinct `Order Date` per customer (item rows grouped by
  `Survey ResponseID` + `Order Date`); `orders_per_month = distinct orders / 12`
  (full-year rate).
- `Q-amazon-use-how-oft` gives the upper bound of the reported range:
  "Less than 5" -> 5, "5 - 10" -> 10. `underestimator = 1` when
  `orders_per_month` is strictly greater than that upper bound; the open
  "More than 10 times per month" group is excluded (`underestimator = NA`)
  because it cannot underestimate.
- Subsets: full sample; solo account (`Q-amazon-use-howmany` == "1 (just me!)");
  solo account + solo household (`Q-amazon-use-hh-size` == "1 (just me!)").
- `Q-life-changes` is split into negative shocks (lost a job, divorce) and
  logistical changes (moved, had a child, became pregnant); substance use is
  coded as current use ("Yes").

*Why:* decided with Diego before coding the 2021 aggregation (2026-12-15);
resolves the ambiguity of mapping the three survey categories to actual order
frequency.

## D012 — New analysis scripts follow the course R scope

Stages `02`-`05` use base R plus the dplyr verbs and ggplot2 constructs seen in
the supplied course labs (no `data.table` in new analysis scripts). Necessary
helpers outside the lab code (`as.Date`, `write.csv`, `match`, `png`) are used
only for dates, output and id lookup and are flagged in the scripts. Stage
`01_build_dataset.R` keeps its existing `data.table` read/join/write style
(D004) and adds the customer-level aggregation with its own conventions.

*Why:* Diego confirmed (2026-12-15) the base-R + course-lab convention for new
scripts; rewriting stage 01 was not requested. Full models are not re-run on
2022; `06_robustness.R` only checks order rates and underestimator prevalence.

## D013 — Exploratory follow-up on calibration and reporting bias

On the local-only `diego_explore` branch, `07_explore.R` explores an
alternative framing: since `underestimator` is a rare tail (8.8%), it compares
the reported frequency category with the actual order-rate category (`<5`,
`5-10`, `>10` orders/month) and classifies customers as accurate,
over-reporting or under-reporting. It also tests financial exposure
(spend/income) and routine-buying features within a tight order-volume window
(70-120 orders/year), plus main effects of shocks/vulnerabilities and 2021-2022
changes.

*Why:* after the main report showed weak binary-classification AUC, Diego asked
for an exploratory branch to check whether the question framing missed stronger
patterns. `07_explore.R` is exploratory and not wired into `run_all.R`; the
main pipeline and report remain as committed on `diego_prov`.

## D014 — Final report is one integrated PDF with two parts

The final deliverable is `report/report.pdf`, built from
`report/final_report.md`. It keeps the original proposal as **Part I**
(confirmatory) and the exploratory calibration analysis as **Part II**, with a
short bridge explaining the measurement limitations and a separate general
conclusions section. Detailed source notes remain in `report/report.md` and
`report/explore.md`. The PDF includes figures, tables, code excerpts and a
reproducibility appendix; `report/build_pdf.sh` rebuilds it with pandoc and
XeLaTeX.

*Why:* Diego preferred not to discard the proposal work, but also wanted the
more informative questions to be visible. A single two-part report keeps the
narrative coherent and makes the exploratory status of Part II explicit.

## D015 — Part I / Part II split is documented, scripts stay flat

The repository keeps one flat set of numbered R scripts in the project root;
numbering remains the execution order. The two-part structure is documented
instead of encoded in directories: each script header starts with
`Part I (proposal, confirmatory)` for `01`-`06` or `Part II (exploratory, not
in the original proposal)` for `07`, `run_all.R` runs only Part I, and
`docs/script-map.md` explains every script, its inputs/outputs and the data
flow. `README.md` lists Part I, Part II and reporting separately and links to
the map.

*Why:* moving scripts into `R/part1` and `R/part2` would break the documented
`Rscript 01_build_dataset.R` commands, `run_all.R` and the report appendix for
no analytical gain. Header labels plus a script map make the distinction
explicit without a disruptive restructure.

## D016 — Refactor the R pipeline into course scope, keeping outputs unchanged

All analysis scripts (`merge_datasets.R`, `01`-`07`) were refactored to stay
within the course-lab R scope where it was safe and efficient to do so,
superseding the `data.table` exception in D004/D012:

- `merge_datasets.R` and `01_build_dataset.R` now use base `read.csv()` and
  `write.csv()`, with left joins done by base `match()` lookup into aligned
  columns; no `data.table` remains in the pipeline. Runtime and memory stayed
  acceptable on the full files.
- Stages `02`-`07` replaced out-of-scope helpers with covered/base idioms:
  `complete.cases()` -> explicit `is.na` checks, `ave()` -> `cumsum()`,
  `aggregate()`/`tapply()` -> base `split`/`lapply`/`sapply` loops, `cut()` ->
  nested `ifelse()`, `prop.table()` -> table divided by `rowSums()`,
  `as.formula()` -> literal formulas, and dplyr `left_join`/`distinct`/
  `arrange`/`n()`/`.groups` -> `match()`/`unique()`/`order()`/`length()`.
  Silhouette and ROC figures now use the course-lab plotting calls
  (`plot(sil_km3, ...)` and one ROC panel per model).
- Remaining helpers outside the labs are necessary and flagged in the script
  headers: `write.csv`, `png`/`dev.off`, `match`, `as.Date`/`format`,
  `grepl`, `sprintf`/CLI handling, `state.name`/`state.abb`, plus
  `cor(method = "spearman")`, `confint.default`/`pnorm` (multinomial
  summaries), `multinom(maxit = 300)` (convergence), `unclass` (loadings
  extraction) and profile `confint` on `glm`.

*Why:* keeps the project code close to what Diego has seen in the course labs
without changing analytical results or materially slowing the pipeline. All
generated numerical tables were checked byte-for-byte against the previous run
(`customers` CSVs compared by value because base `write.csv()` quotes fields
and writes `NA` strings); the merged CSV was checked row-by-row semantically
and is unchanged. Only the two refactored figure files changed appearance.

## D017 (2026-12-17) — Correctness fixes for tree pruning, exploratory shipping and report consistency

A full audit of scripts, reports and docs found and corrected several issues:

- `04_classification.R`: the 1-SE tree rule now picks the largest acceptable CP
  (the simplest tree, here a single root at CP = 0.0043) instead of the most
  complex acceptable tree; the tree plot handles the root-only tree. Report
  tables, figures and text now reflect the root-only tree (AUC = 0.500).
- `07_explore.R`: empty/NA `Shipping Address State` is treated as missing
  rather than as out-of-state shipping (which had inflated the other-state
  share and its under-report odds ratio); about 4.8% of 2021 item rows have a
  blank state (8,589 of them gift cards/wraps, plus downloadable games, e-books
  and some food), and the reports now flag that this missingness is assumed
  unrelated to reporting error; empty ASIN codes are excluded from
  repeat-purchase measures; single-row customers have category entropy per row
  set to 0; actual order rate exactly equal to 10/month is classified as
  `5-10` (consistent with D011's strict `>10` cutoff); "Prefer not to say" for
  diabetes/wheelchair is coded as missing. The script also now computes the
  stratified any-misreport test AUC, the 2022 spend change and the median
  per-customer relative order-rate change reported in Part II.
- Reports (`report/explore.md`, `report/final_report.md`,
  `report/final_report_5p.md`, `report/report.md`) were updated to the
  reproducible outputs: any-misreport test AUC is 0.638 (not 0.732), other-state
  shipping is not associated with under-reporting once missing states are
  fixed, and all numerical tables/captions were refreshed. The duplicated
  paragraph, stale K=1..10 caption, wrong `final_report.pdf` citation and
  script-map inputs/5-page report references were also fixed.
- `merge_datasets.R` now writes missing values as empty strings (`na = ""`),
  matching the historical Python helper and avoiding literal `"NA"` round-trip
  issues.

*Why:* the report and pipeline must be internally consistent and reproducible;
these corrections remove coding errors and stale claims discovered in the
audit.

A second audit pass added four fixes to the same change set:

- `07_explore.R` wrote `explore_metrics_2021.csv` before the 2022 columns were
  added, so the saved file lacked `other_any`, `opm22`, `delta_opm`, `spend22`
  and `delta_spend`; the write is now the last step before reporting.
- 2021 customers without a 2022 row (102 have no 2022 purchases) are treated
  as 0 orders and \$0 spend instead of being dropped, matching the zero-inflated
  reading used elsewhere ("no purchase rows means no purchases"). Reported
  2022 medians changed accordingly (relative order-rate change −3.7%/−6.9%,
  spend change −\$124/−\$28); the saved CSV now carries all 2022 columns for
  downstream checks.
- `repeat_row_share` now divides by the number of valid-ASIN rows instead of
  all priced rows, so the numerator and denominator cover the same rows (no
  numeric change: the affected customers have no valid ASINs and get `NA`).
- `merge_datasets.R` prints the number of matched customers, not the total
  number of purchase customers, in its "customers matched" log line.
- The manual AUC helper in `04_classification.R` and `07_explore.R` now orders
  ROC points by `(FPR, TPR)` so tied FPRs are handled correctly (no numeric
  change on the current data, which has no tied probabilities).

*Why:* each fix removes a silent inconsistency between what the code saves,
what it reports and what the reports claim; none changes a headline result.

## D018 (2026-12-19) — Project review agent suite and model split

Added a shared review suite in `.opencode/agents/`:

- Five read-only reviewers (`security`, `correctness`, `performance`, `tests`,
  `maintainability`), `mode: subagent` with `edit: deny`, reporting findings as
  `P0`–`P3` with file/line evidence.
- Five matching fixers with `edit: allow`, each scoped to its review domain.
- A primary `reviewer-lead` that runs the five reviewers in parallel on the git
  diff, consolidates/deduplicates findings by severity, and (when asked to fix)
  dispatches fixers sequentially in this order: correctness → security →
  performance → tests → maintainability. Fixers run sequentially because they
  share the working tree; correctness comes first so later work builds on
  correct behaviour, and maintainability/docs cleanup comes last to avoid churn.
  After fixing, the reviewers are re-run to verify residual findings.

Model split, chosen for cost/quality balance:

- `performance-reviewer`, `tests-reviewer`, `maintainability-reviewer`:
  `mistral/mistral-5-nano` (cheap, checklist/pattern review).
- `correctness-reviewer`, `security-reviewer`: `mistral/mistral-5-flash`
  (subtle statistical/security issues deserve more than nano).
- `reviewer-lead` and all five fixers: `opencode/deepseek-v4.1-flash-free`
  ("DeepSeek V4.1 Flash 1214 Free"), the newest available DeepSeek V4.1 Flash
  and free, preferred over the paid beta `mistral/deepseek-v4-1-flash-1017`.
  Code-editing agents get the stronger model.

*Why:* keep the five parallel reviews inexpensive while giving the agents that
edit the analysis code the strongest available model; the fixed hierarchy
prevents fixers from overwriting each other and keeps fixes reviewable. The
suite follows the project non-negotiables (course R scope, no
`data.table`/`fread`, no CSV in git, D011/D017 definitions, append-only
decisions).

## D019 (2026-12-19) — Shared course reference notes under `docs/course/`

Added curated Markdown summaries of the new course materials Diego supplied in
`Context/` (2026-12-19 batch): Ch2–Ch5 statistical-learning concepts (resampling
and evaluation, unsupervised learning, supervised learning, regression and
prediction), coding conventions from the lab scripts and example projects, and
content summaries of the two worked examples (airline satisfaction Project 1 and
the Telco churn case study).

- Shared notes live in `docs/course/` with index `docs/course/README.md`;
  `AGENTS.md` and `.opencode/skills/course-notes/` point agents there.
- The global `r-course-scope` skill remains the exact index of R constructs
  seen in course lab code (D009/D010); it now also ingests the new
  `Context/Code-20261219/` resampling lab scripts and their raw copies live in
  `~/.local/share/opencode/r-course-scope/materials/`, never in the repo.
- Raw course files (`Context/` PDFs, HTMLs and lab scripts) are **not**
  committed; only the distilled notes are shared. Example-project code
  (`caret`, `factoextra`, `psych`, `pROC`, etc.) is recorded as content
  reference, not as repo/lab default style.

*Why:* agents need durable, discoverable memory of the course concepts,
conventions and worked examples without bloating the repo with raw course
material or mixing example-project packages into the pipeline (D012/D016).

## D020 (2026-12-19) — Course-lab case-study content notes from existing raw materials

Added content notes for the three earlier lab handouts (S1–S3: penguins, wine,
iris) under `docs/course/examples-lab-*.md`. The raw HTMLs were already stored
outside the repo in `~/.local/share/opencode/r-course-scope/materials/` (see its
`MANIFEST.md`, 2026-12-15 batch), so no re-supply was needed. The global
`r-course-scope` skill continues to index only the R syntax; the repo notes
capture the analysis content, results and workflow. `docs/course/README.md`,
the `course-notes` skill and `AGENTS.md` link the new notes.

## D021 (2026-12-19) — Review agents check soft course alignment

Extended the review/fix agent suite (D018) so agents distinguish correctness
from **course alignment**: code can be technically correct yet differ from what
was taught/seen in class labs.

- All review/fix agents now point to `docs/course/README.md`,
  `docs/course/coding-conventions.md` and the global `r-course-scope` skill as
  the reference for lab-taught constructs, idioms and packages.
- `maintainability-reviewer` owns the primary course-alignment pass and reports
  hard D012/D016 violations separately from soft alignment findings (valid but
  non-class-taught packages/idioms/helper workflows). It labels valid
  analytical-method differences that change results `decision-needed` instead
  of calling them bugs.
- `reviewer-lead` requires a course-alignment pass from reviewers, consolidates
  hard violations vs soft alignment vs `decision-needed`, and passes soft
  alignment findings to `maintainability-fixer`.
- `maintainability-fixer` may align non-incorrect constructs to course-taught
  equivalents only when outputs are unchanged; result-changing method changes
  are reported back for Diego's decision and recorded as a new append-only
  entry in `docs/decisions.md` if kept.
- Other reviewers/fixers keep their domains but consult the same references so
  suggested fixes stay within course-lab idioms; they flag obvious alignment
  issues without turning valid method choices into bugs.

## D022 (2026-12-19) — R script headers/comments follow `Context/Code-20261219`

During the 2026-12-19 review rewrite, the headers and inline comments of
`merge_datasets.R`, `01`-`07` and `run_all.R` were rewritten to the style of the
resampling lab scripts in `Context/Code-20261219/`:

- Short plain `#` comments and concise `# ====` / `# ----` section dividers; no
  essay-style banners and no multi-paragraph scope notes.
- Each numbered script keeps line 2 as the D015 part label
  (`Part I (proposal, confirmatory) — Stage NN:` or `Part II (exploratory, not
  in the original proposal) — Stage 07:`), then one purpose line, one `Usage:`
  line with the exact CLI defaults, and one compact scope line listing the
  helpers actually used outside the labs (now including the `normalizePath`
  output guards, `commandArgs`/`system2` CLI plumbing and `dir.create` for
  figures).
- Feature/model definitions moved next to the code that uses them (feature list
  by `feature_vars`, K rationale by the K choice, the D011 underestimator rule
  as a short comment by `upper_map`), and short explanatory comments added by
  earlier fixes are kept to one line.

No code logic, seeds, printed strings or outputs changed. `docs/script-map.md`
and `README.md` remain the place for the stage overview and definitions. This
supersedes no earlier decision.

## D023 (2026-12-19) — `data.table` statements in D004/D012 are void per D016

D004 and D012 describe an early `data.table` read/join/write implementation of
`merge_datasets.R`/`01_build_dataset.R` (~"only uses `data.table` for
joining/writing"). D016 refactored the whole pipeline to base R (`read.csv()`,
`match()` joins, `write.csv()`) and no `data.table` call remains (checked by
`tests/`). The `data.table` statements in D004 and D012 are therefore void; the
`data.table::fread` ban itself still stands. The historical entries are left
unchanged (append-only).

## D024 (2026-12-19) — Part II is no longer local-only

`07_explore.R` and `report/explore.md` are now part of the shared repository and
the integrated two-part report (D014); they are no longer developed on a
personal branch. This supersedes the "local-only `diego_explore` branch"
branch-status claim in D013 — D013's analytical content (exploratory reframing,
volume window, main effects) still stands.

## D025 (2026-12-19) — CI hardening

`.github/workflows/checks.yml` hardened:

- The parse step passes file names as arguments to `Rscript` (read NUL-separated,
  not interpolated into R source), so names with spaces or quotes are safe.
- The data guard checks a denylist of data extensions (`csv`, `tsv`, `psv`,
  `rds`, `rda`, `rdata`, `parquet`, `feather`, `json`, `sas7bdat`, `xlsx/xls`)
  and now runs on pushes to `main`/`dev` as well as pull requests; on push the
  whole pushed range (`github.event.before`..`HEAD`, falling back to `--root`
  for a new branch) is checked, and file names are read NUL-separated.
- `bash -n` checks the report build scripts and the `tests/test_*.R` suite runs
  in CI.
- `.gitignore` covers LaTeX intermediates (`report/*.aux`, `*.log`, `*.toc`,
  `*.out`, `*.fls`, `*.fdb_latexmk`) and `*.Rout`.

## D026 (2026-12-19) — Lightweight `tests/` encode definitions and report consistency

Added a dependency-free base-R test suite (`Rscript tests/run_tests.R`):

- `tests/test_helpers.R` pins the D011 `underestimator` boundary, the D017
  actual-rate binning (exactly 10/month -> `5-10`), the blank-shipping-state and
  blank-ASIN handling, the single-row entropy rule, the "Prefer not to say"
  diabetes/wheelchair coding, the metric zero-denominator/AUC guards, seeded
  splits, the multinomial convergence stop, and that the mirrored code snippets
  are still present in the scripts (drift guard, D030).
- `tests/test_consistency.R` checks report text consistency, that
  `docs/script-map.md` mentions every root script, the D015 part label on line 2,
  the `run_all.R` stage order (and its description in README/script-map/
  final report), no `data.table`/`fread` call and `write.csv(row.names = FALSE)`.

The helper copies mirror the scripts verbatim, so they must be kept in sync
whenever those scripts change.

## D029 (2026-12-19) — Report-consistency corrections in the review rewrite

The 2026-12-19 rewrite reconciled the reports with the reproducible outputs:

- Account-sharing odds ratios are 2.34-4.35 for the Part I binary
  `underestimator` model, and 2.09-3.20 for the Part II any-misreport model;
  the two ranges are not interchangeable.
- Income contrasts in reports are stated against the `$150,000 or more`
  reference (lower income groups have lower misreport odds). Part II
  (`07_explore.R`) and stage 05 set this reference explicitly; stage 04 keeps
  the alphabetical factor order (`$100,000 - $149,999` reference) because
  re-encoding the levels changes the seeded random forest and would require a
  committed re-run of the Part I outputs.
- Actual order rate exactly equal to 10/month is binned as `5-10` (D017), the
  2022 order-rate delta is reported by direction, undefined metrics are `NA`
  (not NaN/Inf), the single-item count is 85 in total (83 with a defined
  `underestimator`), Factor1 is labelled by its loadings (price level /
  high-ticket), and the small-cell caveat (D028) is restated.
- The shipped `classification_results_2021.csv` reports random-forest AUC 0.692
  (specificity 0.998, precision 0.000). A re-run in a different R session gave
  0.683 because the forest draws from the session RNG; the report's 0.67-0.68
  range covers both, and the committed CSVs are regenerable with
  `Rscript 04_classification.R`.

## D028 (2026-12-19) — Small-cell privacy caveat

Cells with fewer than about 10 respondents (especially solo-household shock
cells) are indicative only and are not interpreted. The survey microdata are not
published, so these counts are treated as non-identifying.

## D030 (2026-12-19) — Plumbing, guards and test drift detection in the review rewrite

- `02_features.R` no longer takes the unused `customers_<year>.csv` path
  argument (`Rscript 02_features.R [year] [items.csv] [orders.csv]
  [features.csv]`); outputs were verified byte-identical.
- `merge_datasets.R`, `01_build_dataset.R`, `02_features.R` and
  `03_clustering.R` refuse to write an output over an input file
  (`check_output_path()`), and `04`-`07` gained small input checks (unique ids,
  unparseable dates/prices, unexpected survey answers, factor coverage) so a
  stale intermediate file fails loudly instead of silently shrinking a table.
- `tests/test_helpers.R` now also fails if the code snippets it mirrors are no
  longer present in `01`, `04` or `07` (drift guard).

## D031 (2026-12-19) — `ggplot2` is first-class for figures

`ggplot2` is not a "restricted extra": it is in the course-lab scope (S1) and is
the preferred figure toolkit. New charts should use `ggplot2` whenever it fits
the comparison (grouped/coloured summaries, facets, boxplots, jittered points,
error bars, labelled axes and titles) instead of hand-built base-graphics
combinations; base `graphics` (`plot`, `pairs`, `hist`, `barplot`, `abline`,
`legend`, `par(mfrow = ...)`) stays fine for quick diagnostics, model
diagnostic panels and cases where it is genuinely shorter.

Practical rules, matching what the existing scripts already do:

- Load it with `library(ggplot2)` inside the `suppressPackageStartupMessages({...})`
  block; no `library(tidyverse)` and no `ggsave`.
- Save with `png(path, width, height)`, `print(plot_object)`, `dev.off()`, into
  `report/figures/`, with the year in the file name.
- Build plot data as a plain `data.frame` first (`as.data.frame()`, `aggregate()`,
  `table()` -> `as.data.frame(...)`), because `ggplot()` is fed a data frame and
  `aes()` uses column names; this keeps the course-lab data-prep style.
- Figure code does not change any analysis result, so it needs no new seed; if a
  chart depends on random draws, keep the existing `set.seed(...)` discipline.

*Why:* Diego (2026-12-19) confirmed `ggplot2` is key and should be used whenever
it suits the figure; the earlier framing (D012 "constructs seen in the labs",
`docs/course/coding-conventions.md` "modelling labs use base graphics",
`07_explore.R` header flagging `ggplot2` as out of scope) understated it. This
supersedes that wording only — the `data.table`/`fread` ban (D016, D023) and the
rest of the course-lab scope are unchanged. Existing base-R figures in `03`-`05`
need not be rewritten; migrate them only when a chart is being touched anyway.

## D032 (2026-12-19) — All pipeline figures use `ggplot2`

Diego clarified that the preference in D031 should be applied to every figure in
the repository pipeline, including model diagnostics and the decision tree;
base-graphics plotting is no longer used for these figures. Stages `03`, `04`
and `05` now load `ggplot2` and draw their existing report PNGs with `ggplot()`
and geoms. Stage `07` already used `ggplot2`.

- The elbow, silhouette and PCA figures retain their filenames and underlying
  values. The silhouette is drawn as sorted bars faceted by cluster.
- ROC curves use a faceted ggplot with the diagonal reference line. Random
  forest importance retains both importance measures in a ggplot dot plot.
- The `rpart` tree is laid out from its node numbers and drawn with
  `geom_segment()`/`geom_label()`; the single-root case remains supported.
  Regression diagnostics are rebuilt as four ggplot panels from fitted values,
  residuals, standardized residuals, leverage and Cook's distance, including
  the 0.5/1 Cook's-distance contours in the leverage panel.
- No plotting package beyond `ggplot2` was added. Figure data are prepared as
  base-R data frames, and files are still written with `png()` + `print()` +
  `dev.off()`; `ggsave()` is not introduced.
- Model formulas, samples, seeds and analytical definitions are unchanged.
  `tests/test_consistency.R` now rejects base-graphics calls in root pipeline
  scripts and checks that every figure-producing stage contains `ggplot()`.

*Why:* explicit user instruction on 2026-12-19. This supersedes D031's allowance
for base-graphics diagnostics and its statement that existing figures need not
be migrated. The course-lab package scope and the `data.table`/`fread` ban remain
unchanged.
