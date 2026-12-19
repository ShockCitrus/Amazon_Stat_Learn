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
