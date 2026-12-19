# Coding conventions seen in the course materials

Sources: course lab scripts S1–S3 (recorded in the global `r-course-scope`
skill), `Context/Code-20261219/`, and the two example projects. The global
skill remains the exact "is this R construct seen in lab code?" index; this page
summarises the conventions agents should imitate.

## What new repository code should look like

Instructional lab code and the repo pipeline agree on the core style:

- **Base R by default**: `read.csv()`, `data.frame()`, `<-`, `$`,
  `df[row, col]`, `ifelse()`, `table()`, `lm()`, `glm()`, `predict()`.
- **`ggplot2` for every pipeline figure**: in lab scope (S1) and required by
  D032, including grouped summaries, facets, boxplots, trees and model
  diagnostics. Prepare data frames and draw with geoms; do not use base
  `graphics` plotting calls. Save with `png()` + `print()` + `dev.off()`
  (never `ggsave`). D032 explicitly approves the additional ggplot2
  geoms/scales/facets/coords/theme customisation needed for repo figures,
  even when they are not shown in S1; it does not approve other plotting
  packages.
- **Formula interface**: `y ~ x1 + x2`, `y ~ .` when appropriate;
  `predict(fit, newdata = ..., type = "response" | "class" | "prob")`.
- **Limited tidyverse**: only the constructs in S1 (dplyr `select`, `filter`,
  `count`, `group_by`, `summarise`, `drop_na`, `%>%`; ggplot2 geoms). `ggplot2`
  is required for pipeline figures (D032), including diagnostics. `|>` never
  appears.
- **Manual metrics and loops**: write small helpers (`classification_metrics`,
  `rmse`) and resample with explicit `for`/`lapply`/`replicate` loops rather
  than calling a modelling framework.
- **Reproducibility**: `set.seed(...)` before every random operation; helper
  functions take a `seed` argument when called repeatedly; inputs read with
  relative paths (no `setwd()`).
- **Naming**: `snake_case` for data/variables (`packet_data`, `train_id`,
  `cv_error`, `boot_means`); models `*_fit`, predictions `*_pred` / `*_test`,
  metrics `*_metrics`, results `*_results`; matrices often uppercase (`X`).
- **Style**: one statement per line, wrapped arguments, short `#` section
  comments and `# ====` banners in the new lab scripts.
- **No packages/frameworks that never appear in the labs**: no `data.table`,
  `caret`, `tidymodels`, `recipes`, `pROC`, `factoextra`, `tidyr`/`forcats` as
  standalone dependencies unless Diego asks. (Note: the older repo scripts
  were refactored to course scope in D016; do not reintroduce `data.table`.)

## Patterns from `Code-20261219/` (resampling lab)

Data generation helper: `make_packet_data(n = 2000, seed = 2026)` calls
`set.seed(seed)`, builds vectors with `rlnorm`, `rnorm`, `runif`, `rbinom`,
`pmin`/`pmax`, `plogis`, returns `data.frame(...)`. A `lost` factor has
`levels = c(0, 1), labels = c("No", "Yes")`.

Hand-written metric helper returns a named vector:

```r
classification_metrics <- function(actual, predicted, positive = "Yes") {
  actual <- factor(actual, levels = c("No", "Yes"))
  predicted <- factor(predicted, levels = c("No", "Yes"))
  tp <- sum(actual == positive & predicted == positive)
  ...
  precision <- if ((tp + fp) == 0) NA_real_ else tp / (tp + fp)
  c(TP = tp, TN = tn, FP = fp, FN = fn, Accuracy = ..., ...)
}
rmse <- function(actual, predicted) sqrt(mean((actual - predicted)^2))
```

Split and evaluation pattern:

```r
set.seed(42)
test_id <- sample(seq_len(nrow(dat)), size = 0.20 * nrow(dat))
train <- dat[-test_id, ]
test <- dat[test_id, ]
```

Train/test error across polynomial degrees:

```r
fits <- lapply(degrees, function(d) lm(y ~ poly(x_scaled, degree = d, raw = TRUE), data = train))
# or Map(function(fit, d) data.frame(...), fits, degrees) with do.call(rbind, ...)
```

Key details: scale `x` using **training** min/max
(`2 * (x - x_min) / (x_max - x_min) - 1`), pass the same transform to test,
use `poly(..., degree = d, raw = TRUE)` inside `lm`/`glm`.

Repeated validation splits: define `fit_and_score(train_id, valid_id, data)`,
loop `for (b in seq_len(B))` with `sample(seq_len(nrow(dat)), size = 0.80 * nrow(dat))`
and `setdiff(seq_len(nrow(dat)), train_id)`, store in
`all_errors <- vector("list", length(B_values))` / `numeric(B)`, plot
`hist()` with `abline(v = mean(...))`.

K-fold CV:

```r
cv_error <- function(data, k = 10, seed = 1) {
  set.seed(seed)
  folds <- sample(rep(seq_len(k), length.out = nrow(data)))
  errors <- numeric(k)
  for (j in seq_len(k)) {
    train <- data[folds != j, ]
    valid <- data[folds == j, ]
    fit <- glm(lost ~ latency_ms + jitter_ms + congestion + signal_db,
               data = train, family = binomial())
    p <- predict(fit, newdata = valid, type = "response")
    pred <- factor(ifelse(p >= 0.50, "Yes", "No"), levels = c("No", "Yes"))
    errors[j] <- mean(pred != valid$lost)
  }
  mean(errors)
}
```

LOOCV by direct loop:

```r
for (i in seq_len(nrow(data))) {
  fit <- glm(..., data = data[-i, ], family = binomial())
  p <- predict(fit, newdata = data[i, , drop = FALSE], type = "response")
  ...
}
```

Hyperparameter tuning: `sapply(degrees, function(d) cv_degree(dat, d, k = 10, seed = 2042))`,
`which.min()`, plot CV error against hyperparameter.
When scaling is part of the procedure, compute `x_min`/`x_max` **inside each
fold from the training part only** and apply to the validation fold.

Bootstrap:

```r
boot_means <- replicate(B, mean(sample(x, size = length(x), replace = TRUE)))
sd(boot_means)                     # bootstrap SE
quantile(boot_means, c(0.025, 0.975))  # percentile CI
```

Nonparametric bootstrap of a fitted coefficient: loop `b in 1:B`, draw
`idx <- sample(seq_len(nrow(dat)), size = nrow(dat), replace = TRUE)`, refit on
`dat[idx, ]`, collect the statistic; check `mean(!(seq_len(n) %in% idx))`
against `exp(-1)` for the ~37% OOB fraction. `library(boot)` is loaded in
`04_cv_examples.R` but no `boot::boot()` call is used in those scripts; the
course example Project 1 uses `boot(data = ..., statistic = ..., R = 500)` and
`boot.ci(..., type = "perc")` — treat that as example-project code.

Workflow script (`08_workflow.R`): reserve test set → tune by CV on training
data only → select best hyperparameter → refit on all training data → evaluate
once on untouched test set.

## Packages seen in lab code vs example projects

- **Course lab scope (S1–S3 + `Code-20261219`)**: base R (`stats`, `utils`,
  `graphics`), `tidyverse`/`ggplot2` (S1 only), `palmerpenguins`, `MASS`,
  `cluster`, `mclust`, `e1071`, `klaR`, `rpart`, `randomForest`, `gbm`,
  `glmnet`, `leaps`, `nnet`, `class::knn`, `boot` (loaded only). `ggplot2` is
  in scope and is required for repository figures (D032); the base-graphics
  plotting in the modelling labs describes those labs, not a repo restriction.
- **Example projects only (not lab default)**: `caret`
  (`createDataPartition`, `train`, `confusionMatrix`, `trainControl`),
  `tidyverse` verbs beyond the S1 subset (`mutate`, `across`, `rename`,
  `recode`) and `library(tidyverse)` imports, `factoextra` (`fviz_nbclust`,
  `fviz_pca*`), `psych`, `corrplot`, `gridExtra`, `plot3D`, `rpart.plot`,
  `pROC`, `ROCR`, `boot::boot`/`boot.ci`, `skimr`, `VIM`, `forcats`,
  `neuralnet`, `xgboost`, `outliers`. Code in the example HTMLs also uses
  `library(tidyverse)` + `ggsave` and `knitr`/R Markdown chunks; do not copy
  those imports into the repo pipeline. (`dplyr` itself is in the lab scope;
  only the verbs outside the S1 subset are example-only. Packages listed above
  as lab scope — `MASS`, `cluster`, `mclust`, `e1071`, `rpart`,
  `randomForest`, `gbm`, `glmnet` — appear in the example projects too, but
  are taught in the labs, so they stay in the lab-scope list.)

## Repository-specific non-negotiables (from `AGENTS.md` / D016)

- Read CSVs with base `read.csv()` or `readr::read_csv()`; **never**
  `data.table::fread()` (corrupts quoted product titles).
- No `data.table` in the pipeline; joins via base `match()`; outputs via
  `write.csv()`; helper functions outside lab scope must be flagged in the
  script header and in `docs/decisions.md`. `ggplot2` is **in** lab scope and is
  required for figures (D032), so it needs no scope flag.
- Never commit CSV or generated data; one numbered script per analysis stage;
  `set.seed(...)` for stochastic work; imperative one-line commit messages;
  branch from `dev` and PR into `dev`.
- The repo scripts already implement these rules — prefer matching the
  surrounding script style when editing stages `01`–`07`.
