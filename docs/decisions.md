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

## D011 — Adopt the `definitivo update` 01–06 scripts as the pipeline

The pipeline on `dev` is the six-stage `01_build_dataset.R`–`06_robustness.R`
set from the `definitivo update/` folder of the team's
`update_plot+reduction` branch (2026-12-19 state), copied verbatim to the
repository root and replacing `01_build_dataset.R`. Later stages call
`source()` on earlier scripts when their objects are not already in memory, so
each can run from the repository root.

*Why:* that folder was the version the team was actually working with; the
source branch keeps its own duplicate scripts and folder untouched rather than
being merged into `dev`.

## D012 — Branch protection enforced on `main` and `dev` (supersedes part of D003)

On 2026-12-20 the repository is public, so the ruleset `protect-main-dev` was
enabled on `refs/heads/main` and `refs/heads/dev`, replacing the "convention
only" part of D003. It blocks deletions and force-pushes, requires a pull
request with one approving review and review from the code owner in
`.github/CODEOWNERS` (`@ShockCitrus`), and requires the `checks` status check
with the branch up to date. Repository admins (the code owner) can bypass the
ruleset for emergencies or to merge their own PRs.

*Why:* on 2026-12-20 eight commits adding scripts 01–06 were pushed directly
to `main`, bypassing `dev`, PR review and CI; the team agreed that `main` and
`dev` must only move through reviewed PRs, and as a public repo GitHub
rulesets are free.

## D013 — Reconcile `feature/metaluni-scripts` with `dev` and fix pipeline issues

The branch was merged with `dev` so it keeps dev's docs, decision log, code
ownership and agent memory while keeping the branch's six `01`–`06` pipeline
scripts as the authoritative analysis implementation (superseding D011's
`update_plot+reduction` copies on this branch). Scope and definitional fixes:

- `01_build_dataset.R` accepts an optional year CLI argument
  (`Rscript 01_build_dataset.R 2022`); the older D006 path arguments are not
  implemented. Later stages default to `year <- 2021` and source earlier
  scripts, using explicit integer year attributes to guard against stale
  objects. `01` keeps only the five purchase columns used downstream and does
  not attach survey answers to every item row.
- The analysis population is customers with purchases in the analysis year
  (165 survey respondents have no 2021 purchases). Duplicate survey IDs are
  warned and first-row retained; unmatched purchase IDs are warned.
- Survey blanks in multi-select `Q-life-changes` are treated as "none of the
  listed changes" (local data: 3,384 of 5,027 blank); true `NA` stays `NA`.
  `"Prefer not to say"` for substance use is coded `NA`, not 0.
- Single-item customers have undefined `sd_item_price` and are excluded from
  complete-case FA/downstream models (counts are printed). Blank/missing
  `Category` means unknown variety (`NA`), not zero categories. Features are
  item-row based while `order_spend = price * quantity`; `mean_item_price` is
  the average unit price per item row. `orders_per_month` uses the 12-month
  denominator; the underestimator boundary is strict `>` (`5.0` is not an
  underestimator) and `>10 times per month` remains `NA`/excluded by design.
- K = 3 in `03` is an interpretability choice; WCSS and mean silhouettes for
  K = 2..5 are printed. The threshold table in `04` is descriptive on the
  single test split and is not used to select a cutoff.
- Decision trees/random forests in `04`, the proposal's overspending outcome,
  and the solo-account + solo-household regression model in `05` are
  intentionally out of scope.
- `06_robustness.R` is a descriptive 2022 order-rate/prevalence check using the
  same fixed 2021 self-report (the survey has no timestamp; `04`/`05` are not
  refitted for 2022). It writes `robustness_transitions_2022.csv` alongside
  `robustness_2022.csv`.

Also corrects D004's statement about `01` using `data.table`: `01` uses base R
only, and `data.table` is only used by `merge_datasets.R` for joining/writing
(never `fread`).

Detailed decisions and reasons for the substantive data/analysis questions
(missingness, blanks, “Prefer not to say”, units, boundaries, modelling scope)
are recorded in `docs/resolved-open-questions.md`.
