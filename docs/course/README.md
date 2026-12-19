# Course reference notes

Distilled notes from the statistical-learning course materials Diego supplied
(`Context/`, 2026-12-19 batch) and from the earlier course-lab handouts stored
in the global `r-course-scope` materials folder (2026-12-15 batch). These notes
are **shared project memory** for agents: statistical-learning concepts, course
R coding conventions, and worked example projects/lab case studies (content and
analysis workflow, not the HTML formatting).

Raw course files stay outside git. Do not commit `Context/` or copy raw course
files into the repository; raw copies live in
`~/.local/share/opencode/r-course-scope/materials/` (see its `MANIFEST.md`).

## Where to look

| If you are... | Read |
|---|---|
| writing, changing or reviewing R analysis code | [coding-conventions.md](coding-conventions.md), then `AGENTS.md` and the global `r-course-scope` skill |
| choosing or explaining a resampling / evaluation method | [concepts-resampling.md](concepts-resampling.md) |
| doing PCA, factor analysis or clustering | [concepts-unsupervised.md](concepts-unsupervised.md) |
| doing classification, trees or ensembles | [concepts-supervised.md](concepts-supervised.md) |
| doing regression, model selection or regularisation | [concepts-regression.md](concepts-regression.md) |
| reusing a complete project workflow / analysis structure | [examples-project1-airline.md](examples-project1-airline.md), [examples-churn-case-study.md](examples-churn-case-study.md) |
| following the course-lab case-study workflows | [examples-lab-penguins.md](examples-lab-penguins.md), [examples-lab-wine.md](examples-lab-wine.md), [examples-lab-iris.md](examples-lab-iris.md) |

## Source map (`Context/`)

| Source | What it is | Covered in |
|---|---|---|
| `Ch2 - Resampling.pdf` | overfitting, train/test error, bias–variance, parameters vs hyperparameters, classification metrics, validation split, repeated splits, LOOCV, k-fold CV, bootstrap, workflow, pitfalls | [concepts-resampling.md](concepts-resampling.md) |
| `Ch3 - Unsupervised Learning.pdf` | PCA, eigenvectors/eigenvalues, explained variance, factor analysis (model, loadings, communality, uniqueness, rotation, estimation, scores), distance measures, K-means, K selection, PAM, kernel K-means, hierarchical clustering, GMM/EM, stability | [concepts-unsupervised.md](concepts-unsupervised.md) |
| `Ch4 - Supervised Learning.pdf` | loss/risk, Bayes classifier, QDA/LDA/naïve Bayes, logistic/multinomial/ordinal regression, classification metrics, ROC/AUC/PR, cost-sensitive decisions, imbalance, k-NN, trees, bagging/RF, AdaBoost, gradient boosting, model selection | [concepts-supervised.md](concepts-supervised.md) |
| `Ch5 - Regression Prediction.pdf` | OLS and assumptions, linear-in-coefficients, high dimensionality/collinearity, R²/adj R²/AIC/BIC, validation/CV, subset/stepwise selection, ridge/lasso/elastic net, k-NN regression, regression trees/ensembles, workflow | [concepts-regression.md](concepts-regression.md) |
| `Code-20261219/00_setup.R`–`08_workflow.R` | dummy "packet loss" lab scripts demonstrating overfitting, metrics, splits, CV/LOOCV, bootstrap and the full workflow | [coding-conventions.md](coding-conventions.md), [concepts-resampling.md](concepts-resampling.md) |
| `Statistical Learning Project 1.html` | Project 1: airline passenger satisfaction (cleaning, EDA, PCA, models, resampling, factor analysis, clustering) | [examples-project1-airline.md](examples-project1-airline.md) |
| `hw1_example1.html` | same Project 1 analysis with code/plot lines shown; not a separate example | [examples-project1-airline.md](examples-project1-airline.md) |
| `Churn case study.html` / linked solution HTML | Telco customer-churn case study: benchmark, ROC threshold, cost-sensitive learning, risk, caret/RF/gbm/XGBoost, subsampling, ensembles | [examples-churn-case-study.md](examples-churn-case-study.md) |

## Earlier course-lab handouts (S1–S3, raw copies outside repo)

These were supplied on 2026-12-15 and are stored as raw HTML in the global
`r-course-scope` materials folder. The global skill indexes their R syntax; the
notes below summarise their analysis content.

| Source | File | What it is | Covered in |
|---|---|---|---|
| S1 | `penguins_case_study.html` | Palmer penguins: EDA, bootstrap SE/CI and group difference, PCA on 4 body measurements (ggplot2 figures) | [examples-lab-penguins.md](examples-lab-penguins.md) |
| S2 | `wine_case_study.html` | Wine dataset: factor analysis (3 factors), clustering comparison (K-means, PAM, kernel k-means, hierarchical, GMM), classifiers (QDA/LDA/naive Bayes/RDA/k-NN) | [examples-lab-wine.md](examples-lab-wine.md) |
| S3 | `iris_case_study_students.html` | Iris: binary/multinomial logistic, thresholds/ROC/PR/costs, trees/bagging/RF/boosting; OLS, subset selection, ridge/lasso/elastic net, k-NN, regression trees | [examples-lab-iris.md](examples-lab-iris.md) |

## Three code layers — do not mix them up

1. **Course-lab scope** (the global `r-course-scope` skill + `Code-20261219/`):
   base R, formula models, hand-written loops/metrics, limited tidyverse in S1
   plus `ggplot2` for every repository figure (in scope and required by D032),
   packages seen in labs (`rpart`, `randomForest`, `gbm`, `glmnet`,
   `leaps`, `nnet`, `MASS`, `cluster`, `mclust`, `e1071`, `klaR`, `boot`).
2. **Example-project code** (Project 1 and churn): richer third-party packages
   (`tidyverse`, `caret`, `factoextra`, `psych`, `corrplot`, `pROC`,
   `rpart.plot`, `boot::boot`, `skimr`, `VIM`, `xgboost`, …). Useful as workflow
   and analysis content, but **not** the default for new repo code.
3. **This repository's pipeline rules** (`AGENTS.md`, `docs/decisions.md`):
   base `read.csv()`/`write.csv()`, never `data.table::fread()`/no `data.table`
   in the pipeline (D016), joins via `match()`, `set.seed()` for stochastic
   steps, no CSV/generated data in git. See [coding-conventions.md](coding-conventions.md)
   and the existing `docs/decisions.md`.

When in doubt, follow the repo rules first, then the course-lab scope for new R
code; treat example-project packages as optional inspiration and ask Diego
before introducing a package not in the lab scope.
