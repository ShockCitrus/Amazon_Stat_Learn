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

## D013 — Single-file script is the tutor deliverable

The tutor requires the whole analysis in one R file. `amazon_analysis.R` combines
stages `01`-`06` (plus an optional `merge` subcommand equivalent to
`merge_datasets.R`) into one script with one function per stage, run in order by
`main()`. It does not `source()` the numbered scripts, uses the same seeds
(`16487`, `124`), and writes the analysis outputs. On `dev` the numbered scripts
remain untouched for stage-by-stage development and reference; `README.md`
documents the single-file entry point. The script was verified end-to-end in a
clean directory, with all 16 generated CSVs matching the reconciled six-stage
outputs (`cmp`), and with the `2022`, `source()`, invalid-year/missing-input and
`merge` paths checked.

## D014 — Corrected five-page report lives in `report/`

The submitted report had stale numbers and figures from an earlier draft. The
corrected report is `report/Do_We_Really_Know_Report_Corrected.pdf` (5 pages),
with LaTeX source, `report/make_figures.R` and regenerated figures. It is built
from current pipeline outputs: 4,775 complete FA rows, 4,349 complete
classification rows, 2-factor varimax FA, K = 3 as an interpretability choice,
updated AUCs/ORs/CIs, observational associations (no causal wording), no
tree/random-forest claims, and the 2022 check described as descriptive. Figures
are regenerated by `report/make_figures.R`, which re-fits the FA and logistic
models with the same seeds as stages `02`/`04`. Authors are listed as "Diego
Madroñal, Daniel Pérez and Zhe Chen"; the final note on regenerating figures was
removed because the submission includes only the long R script and the report
PDF.

## D015 — CSV outputs are optional and disabled by default

`amazon_analysis.R` keeps stage results in memory and writes no CSVs by default,
so a normal run leaves the working directory clean. CSV writing is gated by the
script-level flag `SAVE_CSVS` (`FALSE` by default); set it to `TRUE` before
sourcing or edit the default to write the generated CSVs. The CSVs are only
needed by `report/make_figures.R` and for manual inspection; the analysis stages
do not read them. The explicit `merge` subcommand still writes
`amazon_merged.csv` because producing that file is its purpose.

*Why:* the submitted single-file script should not leave 16 generated CSVs
(including two large filtered item-level files) in the teacher's working
directory when they are not required for the analysis.

## D016 — Full-history merge is discoverable from RStudio

`amazon_analysis.R` exposes the full-history item-level merge through a
top-level `RUN_FULL_MERGE_ONLY` switch (default `FALSE`). Setting it to `TRUE`
and clicking Source / Run All in RStudio builds `amazon_merged.csv` (all years,
equivalent to `merge_datasets.R`) and stops without running the analysis. The
terminal equivalent remains `Rscript amazon_analysis.R merge`. Normal
Source / Run All keeps running only the analysis and does not write
`amazon_merged.csv`; in an interactive session the script also prints a short
reminder about the merge switch and terminal command.

*Why:* the tutor receives only the single R script and the report; the merge
code was already in the script but was reachable only through `commandArgs()`,
which is easy to miss when opening and running the file in RStudio.

## D017 — Document inputs, outputs and optional full merge in script and report

The header of `amazon_analysis.R` and the final report now state explicitly that
only `amazon-purchases.csv` and `survey.csv` are required inputs, that
`amazon_merged.csv` is not an input and is not needed for the analysis, and
that the full-history merge is an optional separate output produced only via
`RUN_FULL_MERGE_ONLY <- TRUE` or `Rscript amazon_analysis.R merge`. `SAVE_CSVS`
is documented as controlling only the intermediate analysis CSVs and never
creating `amazon_merged.csv`.

*Why:* the tutor runs the single script from RStudio; the optional full merge
must not look like a prerequisite, and the normal run must be understandable
with only the two original CSV files.
