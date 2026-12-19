# Lightweight checks for the analysis scripts (no data, no packages).
# Run from the repository root: Rscript tests/test_helpers.R
# Each helper below is a verbatim copy of the function body in the script named
# in its comment; if the script changes, update the copy here too.

# ==== Setup ====
test_dir <- dirname(sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE)[1]))
source(file.path(test_dir, "helpers.R"))

# ============================================================
# D011: underestimator boundary (01_build_dataset.R, lines 136-147)
# ============================================================
upper_map <- c("Less than 5 times per month" = 5,
               "5 - 10 times per month"      = 10,
               "More than 10 times per month" = NA_real_)
underestimator <- function(orders_per_month, reported_often) {
  reported_upper <- as.numeric(upper_map[reported_often])
  ifelse(is.na(reported_upper), NA_integer_,
         as.integer(orders_per_month > reported_upper))
}

# "Less than 5": > 5 underestimates, exactly 5 does not.
check_equal("underestimator: 5.01 > 5 -> 1", underestimator(5.01, "Less than 5 times per month"), 1L)
check_equal("underestimator: 5 == 5 -> 0", underestimator(5, "Less than 5 times per month"), 0L)
# "5 - 10": > 10 underestimates, exactly 10 does not (D011 strict >).
check_equal("underestimator: 10.01 > 10 -> 1", underestimator(10.01, "5 - 10 times per month"), 1L)
check_equal("underestimator: 10 == 10 -> 0", underestimator(10, "5 - 10 times per month"), 0L)
# Open "More than 10" group is excluded.
check_equal("underestimator: 'More than 10' -> NA", underestimator(50, "More than 10 times per month"), NA_integer_)

# ============================================================
# D017: actual-rate binning (07_explore.R, lines 174-175)
# ============================================================
rate_bin <- function(orders_per_month) {
  b <- ifelse(orders_per_month < 5, "<5",
              ifelse(orders_per_month <= 10, "5-10", ">10"))
  factor(b, levels = c("<5", "5-10", ">10"))
}

check_equal("binning: 4.99 -> '<5'", as.character(rate_bin(4.99)), "<5")
check_equal("binning: 5.00 -> '5-10'", as.character(rate_bin(5)), "5-10")
check_equal("binning: exactly 10 -> '5-10'", as.character(rate_bin(10)), "5-10")
check_equal("binning: 10.01 -> '>10'", as.character(rate_bin(10.01)), ">10")
check_equal("binning: 20 -> '>10'", as.character(rate_bin(20)), ">10")

# ============================================================
# D017: empty/NA shipping state -> NA other-state (07_explore.R, lines 68-73)
# ============================================================
other_state_flag <- function(shipping_state, home_state) {
  ifelse(is.na(home_state) | is.na(shipping_state) | shipping_state == "",
         NA,
         shipping_state != home_state)
}

check_equal("shipping: '' -> NA", other_state_flag("", "CA"), NA)
check_equal("shipping: NA -> NA", other_state_flag(NA_character_, "CA"), NA)
check_equal("shipping: missing home -> NA", other_state_flag("NY", NA_character_), NA)
check_equal("shipping: other state -> TRUE", other_state_flag("NY", "CA"), TRUE)
check_equal("shipping: same state -> FALSE", other_state_flag("CA", "CA"), FALSE)

# ============================================================
# D017: blank ASIN excluded from repeat share (07_explore.R, lines 88-91)
# ============================================================
repeat_row_share <- function(asin) {
  if (sum(!is.na(asin) & asin != "") == 0) NA_real_ else
    1 - length(unique(asin[!is.na(asin) & asin != ""])) / sum(!is.na(asin) & asin != "")
}

# Two valid rows of the same ASIN plus one blank row: blank row is not counted.
check_equal("repeat share: blank ASIN excluded (2 rows, 1 ASIN) -> 0.5",
            repeat_row_share(c("B1", "B1", "")), 0.5)
# Only blank / NA ASINs: undefined, not 0.
check_equal("repeat share: all blank -> NA", repeat_row_share(c("", NA_character_)), NA_real_)
check_equal("repeat share: all distinct -> 0", repeat_row_share(c("B1", "B2")), 0)

# ============================================================
# D017: single-row entropy per row (07_explore.R, lines 196-198)
# ============================================================
entropy_per_row <- function(cat_entropy, n_rows) {
  ifelse(is.na(cat_entropy), NA_real_,
         ifelse(n_rows > 1, cat_entropy / log(n_rows), 0))
}

check_equal("entropy: single known row -> 0", entropy_per_row(0, 1), 0)
check_equal("entropy: single missing-category row -> NA", entropy_per_row(NA_real_, 1), NA_real_)
check_equal("entropy: multi-row divided by log(n)",
            round(entropy_per_row(0.6931472, 2), 6), 1)

# ============================================================
# D017: 'Prefer not to say' -> NA diabetes/wheelchair (07_explore.R, lines 168-171)
# ============================================================
yes_no_na <- function(x) {
  ifelse(x == "Yes", 1L, ifelse(x == "No", 0L, NA_integer_))
}

check_equal("diabetes/wheelchair: 'Yes' -> 1", yes_no_na("Yes"), 1L)
check_equal("diabetes/wheelchair: 'No' -> 0", yes_no_na("No"), 0L)
check_equal("diabetes/wheelchair: 'Prefer not to say' -> NA",
            yes_no_na("Prefer not to say"), NA_integer_)

# ============================================================
# classification_metrics zero-denominator guards
# (04_classification.R, lines 102-115; copied verbatim)
# ============================================================
classification_metrics <- function(actual, predicted) {
  cm <- table(Actual = factor(actual, levels = c("No", "Yes")),
              Predicted = factor(predicted, levels = c("No", "Yes")))
  TN <- cm[1, 1]; FP <- cm[1, 2]; FN <- cm[2, 1]; TP <- cm[2, 2]
  accuracy <- if (sum(cm) == 0) NA_real_ else (TP + TN) / sum(cm)
  sensitivity <- if (TP + FN == 0) NA_real_ else TP / (TP + FN)
  specificity <- if (TN + FP == 0) NA_real_ else TN / (TN + FP)
  precision <- if (TP + FP == 0) NA_real_ else TP / (TP + FP)
  F1 <- if (is.na(precision) || is.na(sensitivity) ||
            precision + sensitivity == 0) NA_real_ else
    2 * precision * sensitivity / (precision + sensitivity)
  c(Accuracy = accuracy, Sensitivity = sensitivity, Specificity = specificity,
    Precision = precision, F1 = F1)
}

# All predictions are "No": precision/F1 undefined, the rest defined.
no_pred <- classification_metrics(c("No", "No", "Yes", "Yes"), rep("No", 4))
check("metrics: no positives predicted -> precision NA", is.na(no_pred[["Precision"]]))
check("metrics: no positives predicted -> F1 NA", is.na(no_pred[["F1"]]))
check_equal("metrics: no positives predicted -> accuracy 0.5", no_pred[["Accuracy"]], 0.5)
check_equal("metrics: no positives predicted -> sensitivity 0", no_pred[["Sensitivity"]], 0)
check_equal("metrics: no positives predicted -> specificity 1", no_pred[["Specificity"]], 1)

# Normal 2x2 confusion matrix: TN=5, FP=1, FN=2, TP=4.
normal <- classification_metrics(
  c(rep("No", 6), rep("Yes", 6)),
  c(rep("No", 5), "Yes", rep("No", 2), rep("Yes", 4)))
check_equal("metrics: normal -> accuracy 9/12", normal[["Accuracy"]], 9 / 12)
check_equal("metrics: normal -> sensitivity 4/6", normal[["Sensitivity"]], 4 / 6)
check_equal("metrics: normal -> specificity 5/6", normal[["Specificity"]], 5 / 6)
check_equal("metrics: normal -> precision 4/5", normal[["Precision"]], 4 / 5)
check_equal("metrics: normal -> F1 8/11", normal[["F1"]], 2 * (4 / 5) * (4 / 6) / (4 / 5 + 4 / 6))

# No rows at all: every metric undefined instead of NaN.
empty <- classification_metrics(character(0), character(0))
check("metrics: empty input -> all NA", all(is.na(empty)))

# ============================================================
# Manual AUC on tied probabilities (04_classification.R, lines 117-140)
# ============================================================
roc_values <- function(actual, prob) {
  actual_bin <- ifelse(actual == "Yes", 1, 0)
  roc_thresholds <- sort(unique(c(0, prob, 1)))
  roc_df <- data.frame(Threshold = roc_thresholds, FPR = NA_real_, TPR = NA_real_)
  n_pos <- sum(actual_bin == 1)
  n_neg <- sum(actual_bin == 0)
  for (i in seq_along(roc_thresholds)) {
    pred <- ifelse(prob >= roc_thresholds[i], 1, 0)
    if (n_pos > 0) roc_df$TPR[i] <- sum(pred == 1 & actual_bin == 1) / n_pos
    if (n_neg > 0) roc_df$FPR[i] <- sum(pred == 1 & actual_bin == 0) / n_neg
  }
  roc_df
}

auc_manual <- function(roc_df) {
  if (any(!is.finite(roc_df[, "FPR"])) || any(!is.finite(roc_df[, "TPR"]))) {
    return(NA_real_)
  }
  ord <- order(roc_df[, "FPR"], roc_df[, "TPR"])
  fpr <- roc_df[ord, "FPR"]
  tpr <- roc_df[ord, "TPR"]
  sum(diff(fpr) * (head(tpr, -1) + tail(tpr, -1)) / 2)
}

# Tied probabilities at 0.5 for both classes: no discrimination, AUC = 0.5.
tied <- auc_manual(roc_values(c("No", "No", "Yes", "Yes"), rep(0.5, 4)))
check_equal("auc: tied probabilities -> 0.5", tied, 0.5)

# Perfect separation: AUC = 1 (guards the ordering of ROC points).
perfect <- auc_manual(roc_values(c("No", "No", "Yes", "Yes"), c(0.1, 0.2, 0.8, 0.9)))
check_equal("auc: perfect separation -> 1", perfect, 1)

# One-class test set: FPR or TPR undefined, AUC = NA.
one_class <- auc_manual(roc_values(c("No", "No", "No"), c(0.1, 0.2, 0.3)))
check("auc: one-class test set -> NA", is.na(one_class))

# ============================================================
# 07_explore.R auc_manual_07 (lines 274-287) has the same guards
# ============================================================
auc_manual_07 <- function(actual, prob) {
  n_pos <- sum(actual == 1)
  n_neg <- sum(actual == 0)
  if (n_pos == 0 || n_neg == 0) return(NA_real_)
  thresholds <- sort(unique(c(0, prob, 1)))
  tpr <- fpr <- numeric(length(thresholds))
  for (i in seq_along(thresholds)) {
    pred <- prob >= thresholds[i]
    tpr[i] <- mean(pred[actual == 1])
    fpr[i] <- mean(pred[actual == 0])
  }
  ord <- order(fpr, tpr)
  sum(diff(fpr[ord]) * (head(tpr[ord], -1) + tail(tpr[ord], -1)) / 2)
}

check_equal("auc_manual_07: tied probabilities -> 0.5",
            auc_manual_07(c(0, 1, 0, 1), rep(0.5, 4)), 0.5)
check("auc_manual_07: one-class test set -> NA",
      is.na(auc_manual_07(rep(0, 3), c(0.1, 0.2, 0.3))))

# ==== Optional: seeds and multinomial convergence ====
# The nnet part fits multinom on synthetic data (course scope, but slow);
# skipped in environments without nnet.
has_nnet <- requireNamespace("nnet", quietly = TRUE)
if (!has_nnet) cat("SKIP: nnet convergence test (nnet not installed)\n")

# Seeding: set.seed right before each random step makes it reproducible
# (03_clustering.R seeds before each K fit; 04_classification.R before the split).
seeded_split <- function(seed = 16487) {
  set.seed(seed)
  unlist(lapply(split(seq_len(200), rep(1:2, 100)),
                function(ind) sample(ind, size = floor(0.75 * length(ind)))))
}
check("seeding: seeded split is reproducible",
      identical(seeded_split(), seeded_split()))

# Resetting the seed inside a loop must restore the same stream each time.
set.seed(16487); k1 <- sample(1:100, 10)
for (k in 1:3) set.seed(16487)
k2 <- sample(1:100, 10)
check("seeding: per-iteration reset restores the same stream", identical(k1, k2))

# 07_explore.R (lines 303-311) stops when the multinomial fit did not converge:
# a non-NULL, non-zero convergence code.
multinom_failed <- function(fit) {
  !is.null(fit$convergence) && fit$convergence != 0
}
check("multinom: convergence 0 -> ok", !multinom_failed(list(convergence = 0)))
check("multinom: convergence 1 -> fails", multinom_failed(list(convergence = 1)))
check("multinom: NULL convergence -> ok", !multinom_failed(list(convergence = NULL)))

if (has_nnet) {
  # Small separable problem: multinom converges (code 0) with enough iterations.
  set.seed(123)
  mn_dat <- data.frame(group = factor(rep(c("a", "b"), each = 20)),
                       x = c(rnorm(20, -2), rnorm(20, 2)))
  fit <- nnet::multinom(group ~ x, data = mn_dat, trace = FALSE, maxit = 300)
  check("multinom: synthetic fit converges", !multinom_failed(fit))
  # Too few iterations: convergence code is non-zero (the stop() branch runs).
  fit0 <- nnet::multinom(group ~ x, data = mn_dat, trace = FALSE, maxit = 1)
  check("multinom: maxit = 1 -> non-zero code", multinom_failed(fit0))
}

# ==== Drift: the copies above must still exist in the scripts ====
# Each entry is the exact code text the copied helper mirrors.
repo_root <- normalizePath(file.path(test_dir, ".."), mustWork = FALSE)
read_script <- function(name) {
  path <- file.path(repo_root, name)
  if (!file.exists(path)) return(NULL)
  paste(readLines(path, warn = FALSE), collapse = "\n")
}
snippets <- list(
  "01_build_dataset.R" = c(
    'upper_map <- c("Less than 5 times per month" = 5,',
    'as.integer(customers$orders_per_month >'),
  "07_explore.R" = c(
    'ifelse(metrics$orders_per_month <= 10, "5-10", ">10")',
    'is.na(items$home_state) | is.na(shipping_state) | shipping_state == ""',
    'is.na(metrics$cat_entropy), NA_real_',
    'ifelse(diabetes == "Yes", 1L',
    'if (is.null(mn$convergence) || mn$convergence != 0)'),
  "04_classification.R" = c(
    'accuracy <- if (sum(cm) == 0) NA_real_ else (TP + TN) / sum(cm)',
    'precision <- if (TP + FP == 0) NA_real_ else TP / (TP + FP)',
    'return(NA_real_)',
    'ord <- order(roc_df[, "FPR"], roc_df[, "TPR"])')
)
for (script in names(snippets)) {
  text <- read_script(script)
  if (is.null(text)) {
    cat("SKIP:", script, "not found; drift check skipped\n")
    next
  }
  for (snip in snippets[[script]]) {
    check(paste0("drift: ", script, " still contains '", substr(snip, 1, 40), "...'"),
          grepl(snip, text, fixed = TRUE))
  }
}

finish()
