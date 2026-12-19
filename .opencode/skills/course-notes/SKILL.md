---
name: course-notes
description: Loads the project's shared statistical-learning reference notes (course R coding conventions, concepts for resampling, PCA/FA/clustering, classification and regression, and worked example projects) before writing or reviewing analysis code or explaining methodology.
---

# Course reference notes

Before doing substantive statistical-learning or R analysis work on this
project, read the relevant notes in `docs/course/` (relative to repo root).

1. Start at [docs/course/README.md](../../../docs/course/README.md) for the
   index and the three code layers (course-lab scope, example-project code,
   repo pipeline rules).
2. Read the topic note(s) that match the task:
   - R style, syntax, packages, resampling idioms:
     [coding-conventions.md](../../../docs/course/coding-conventions.md)
   - resampling / overfitting / bias–variance / validation / CV / bootstrap:
     [concepts-resampling.md](../../../docs/course/concepts-resampling.md)
   - PCA, factor analysis, clustering:
     [concepts-unsupervised.md](../../../docs/course/concepts-unsupervised.md)
   - classification, trees, ensembles, model selection:
     [concepts-supervised.md](../../../docs/course/concepts-supervised.md)
   - linear regression, subset selection, regularisation, flexible regression:
     [concepts-regression.md](../../../docs/course/concepts-regression.md)
   - worked analysis workflows:
     [examples-project1-airline.md](../../../docs/course/examples-project1-airline.md),
     [examples-churn-case-study.md](../../../docs/course/examples-churn-case-study.md),
     and course-lab case studies
     [examples-lab-penguins.md](../../../docs/course/examples-lab-penguins.md),
     [examples-lab-wine.md](../../../docs/course/examples-lab-wine.md),
     [examples-lab-iris.md](../../../docs/course/examples-lab-iris.md)
3. For exact "is this R construct seen in the course labs?" questions, also
   consult the global `r-course-scope` skill (`references/index.md`).
4. Follow repository non-negotiables in `AGENTS.md` (`docs/decisions.md` D016):
   base `read.csv()`/`write.csv()`, never `data.table::fread()` or
   `data.table` in the pipeline, `set.seed()` for stochastic steps, no CSV in
   git. Keep new analysis code within course-lab scope unless Diego approves a
   helper outside it.
5. When reviewing a diff, separate **hard course-scope violations** (D012/D016:
   out-of-scope packages/helpers, `data.table`, etc.) from **soft course
   alignment** (technically correct code that differs from class-taught
   packages, idioms, helper loops or workflows). For valid analytical-method
   differences that change results, label `decision-needed` and record an
   append-only decision in `docs/decisions.md` if kept rather than silently
   rewriting.

Do not copy raw course files into the repository or commit `Context/`.
