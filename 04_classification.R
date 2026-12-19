#!/usr/bin/env Rscript
# Part I (proposal, confirmatory) — Stage 04: classification of `underestimator`.
# Purpose: logistic baseline (household/structural + demographics), extended
# logistic (+ shocks, substance use, factor scores), decision tree and random
# forest, on one stratified 75/25 split with hand-coded metrics, ROC and AUC.
#
# Usage: Rscript 04_classification.R [year] [customers.csv] [features.csv]
# Defaults: 2021, customers_<year>.csv, features_<year>.csv
#
# Scope note: outside the labs: `commandArgs`/`sprintf` (CLI), `match` (lookup),
# profile `confint` on glm, `dir.create` (figures), `png`/`dev.off`, `write.csv`.

suppressPackageStartupMessages({
  library(rpart)
  library(randomForest)
})

options(stringsAsFactors = FALSE)

args <- commandArgs(trailingOnly = TRUE)
year           <- if (length(args) >= 1) as.integer(args[1]) else 2021L
customers_path <- if (length(args) >= 2) args[2] else sprintf("customers_%d.csv", year)
features_path  <- if (length(args) >= 3) args[3] else sprintf("features_%d.csv", year)

if (is.na(year)) stop("year must be a 4-digit calendar year, e.g. 2021")
for (p in c(customers_path, features_path)) {
  if (!file.exists(p)) stop(paste(p, "was not found (run earlier stages first)"))
}

customers <- read.csv(customers_path, check.names = FALSE, stringsAsFactors = FALSE,
                      na.strings = c("NA", ""),
                      colClasses = c("Survey ResponseID" = "character"))
features <- read.csv(features_path, check.names = FALSE, stringsAsFactors = FALSE,
                     na.strings = c("NA", ""),
                     colClasses = c(customer_id = "character"))

idx <- match(customers[["Survey ResponseID"]], features$customer_id)
customers$factor1 <- features$factor1[idx]
customers$factor2 <- features$factor2[idx]

# Analysis sample: defined underestimator and complete predictors. The open
# "More than 10" customers have underestimator NA and drop out here.
model_vars <- c("underestimator", "Q-amazon-use-howmany", "Q-amazon-use-hh-size",
                "Q-demos-age", "Q-demos-income", "Q-demos-education",
                "Q-demos-gender", "negative_shock", "logistical_shock",
                "current_smoker", "current_marijuana", "current_alcohol",
                "factor1", "factor2")
complete_row <- rep(TRUE, nrow(customers))
for (v in model_vars) complete_row <- complete_row & !is.na(customers[[v]])
dat <- customers[complete_row, , drop = FALSE]
dat$Y <- factor(ifelse(dat$underestimator == 1L, "Yes", "No"), levels = c("No", "Yes"))
dat$howmany <- factor(dat[["Q-amazon-use-howmany"]])
dat$hh_size <- factor(dat[["Q-amazon-use-hh-size"]])
dat$age <- factor(dat[["Q-demos-age"]])
# Income levels in the original alphabetical order: the reference is
# "$100,000 - $149,999" and changing the order changes the random forest
# (D027).
dat$income <- factor(dat[["Q-demos-income"]],
                     levels = c("$100,000 - $149,999", "$150,000 or more",
                                "$25,000 - $49,999", "$50,000 - $74,999",
                                "$75,000 - $99,999", "Less than $25,000",
                                "Prefer not to say"))
dat$education <- factor(dat[["Q-demos-education"]])
dat$gender <- factor(dat[["Q-demos-gender"]])
# Small "Prefer not to say" gender group merged into "Other" (near-empty level).
dat$gender <- factor(ifelse(as.character(dat$gender) == "Prefer not to say",
                            "Other", as.character(dat$gender)))

# ---- Sample and split ----
cat(sprintf("year                  : %d\n", year))
cat(sprintf("customers with defined underestimator : %s\n",
            sum(!is.na(customers$underestimator))))
cat(sprintf("modelling sample      : %s (underestimator = 1: %s, %.1f%%)\n",
            format(nrow(dat), big.mark = ","), sum(dat$Y == "Yes"),
            100 * mean(dat$Y == "Yes")))

# Stratified 75/25 split by class.
set.seed(16487)
train_index <- unlist(
  lapply(split(seq_len(nrow(dat)), dat$Y), function(ind) {
    sample(ind, size = floor(0.75 * length(ind)))
  })
)
train_dat <- dat[train_index, ]
test_dat <- dat[-train_index, ]
train_dat$Y <- droplevels(train_dat$Y)
test_dat$Y <- droplevels(test_dat$Y)
cat(sprintf("train / test          : %s / %s (test positives: %s)\n",
            nrow(train_dat), nrow(test_dat), sum(test_dat$Y == "Yes")))

# ---- Metrics helpers ----
# Manual metrics and ROC/AUC.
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
  # Undefined when the test set has only one class.
  if (any(!is.finite(roc_df[, "FPR"])) || any(!is.finite(roc_df[, "TPR"]))) {
    return(NA_real_)
  }
  ord <- order(roc_df[, "FPR"], roc_df[, "TPR"])
  fpr <- roc_df[ord, "FPR"]
  tpr <- roc_df[ord, "TPR"]
  sum(diff(fpr) * (head(tpr, -1) + tail(tpr, -1)) / 2)
}

# ---- Logistic regressions ----
baseline_formula <- Y ~ howmany + hh_size + age + income + education + gender
extended_formula <- Y ~ howmany + hh_size + age + income + education + gender +
  negative_shock + logistical_shock + current_smoker + current_marijuana +
  current_alcohol + factor1 + factor2

logit_base <- glm(baseline_formula, data = train_dat, family = binomial)
logit_ext  <- glm(extended_formula, data = train_dat, family = binomial)

# Solo-account check for the extended model (`howmany` is constant: dropped).
solo_formula <- Y ~ hh_size + age + income + education + gender +
  negative_shock + logistical_shock + current_smoker + current_marijuana +
  current_alcohol + factor1 + factor2
solo_train <- train_dat[train_dat[["howmany"]] == "1 (just me!)", ]
solo_test <- test_dat[test_dat[["howmany"]] == "1 (just me!)", ]
solo_train$Y <- droplevels(solo_train$Y)
solo_test$Y <- droplevels(solo_test$Y)
logit_ext_solo <- glm(solo_formula, data = solo_train, family = binomial)
logit_ext_solo_pred <- ifelse(predict(logit_ext_solo, newdata = solo_test,
                                      type = "response") >= 0.5, "Yes", "No")

prob_base <- predict(logit_base, newdata = test_dat, type = "response")
prob_ext  <- predict(logit_ext, newdata = test_dat, type = "response")
pred_base <- ifelse(prob_base >= 0.5, "Yes", "No")
pred_ext  <- ifelse(prob_ext >= 0.5, "Yes", "No")

# ---- Decision tree (Gini, 1-SE pruning) ----
tree_fit <- rpart(Y ~ howmany + hh_size + age + income + education + gender +
                    negative_shock + logistical_shock + current_smoker +
                    current_marijuana + current_alcohol + factor1 + factor2,
                  data = train_dat, method = "class",
                  parms = list(split = "gini"),
                  control = rpart.control(cp = 0, minsplit = 2, maxdepth = 10))
cp_table <- tree_fit$cptable
min_xerror_row <- which.min(cp_table[, "xerror"])
cp_limit <- cp_table[min_xerror_row, "xerror"] + cp_table[min_xerror_row, "xstd"]
acceptable_rows <- which(cp_table[, "xerror"] <= cp_limit)
# cptable runs from largest to smallest CP, so the 1-SE rule takes the largest
# CP among the acceptable rows (the simplest tree).
best_row <- acceptable_rows[which.max(cp_table[acceptable_rows, "CP"])]
best_cp <- cp_table[best_row, "CP"]
pruned_tree <- prune(tree_fit, cp = best_cp)
pred_tree <- predict(pruned_tree, newdata = test_dat, type = "class")
prob_tree <- predict(pruned_tree, newdata = test_dat, type = "prob")[, "Yes"]

# ---- Random forest ----
set.seed(123)
rf_fit <- randomForest(Y ~ howmany + hh_size + age + income + education +
                         gender + negative_shock + logistical_shock +
                         current_smoker + current_marijuana + current_alcohol +
                         factor1 + factor2,
                       data = train_dat, ntree = 300, importance = TRUE)
pred_rf <- predict(rf_fit, newdata = test_dat)
prob_rf <- predict(rf_fit, newdata = test_dat, type = "prob")[, "Yes"]

# ---- Evaluation ----
models <- list(
  "Logistic baseline" = list(pred = pred_base, prob = prob_base),
  "Logistic extended" = list(pred = pred_ext, prob = prob_ext),
  "Decision tree" = list(pred = pred_tree, prob = prob_tree),
  "Random forest" = list(pred = pred_rf, prob = prob_rf)
)
results <- do.call(rbind, lapply(names(models), function(m) {
  met <- classification_metrics(test_dat$Y, models[[m]]$pred)
  roc_m <- roc_values(test_dat$Y, models[[m]]$prob)
  vals <- round(c(met, AUC = auc_manual(roc_m)), 3)
  data.frame(Method = m, n_test = nrow(test_dat),
             Accuracy = vals[["Accuracy"]],
             Sensitivity = vals[["Sensitivity"]],
             Specificity = vals[["Specificity"]],
             Precision = vals[["Precision"]],
             F1 = vals[["F1"]],
             AUC = vals[["AUC"]])
}))
rownames(results) <- NULL
cat("\nTest-set performance (threshold 0.5):\n")
print(results)

# ~9% positives: at 0.5 almost nothing is predicted positive, so also report
# lower thresholds and rely on AUC for discrimination.
thresholds <- c(0.1, 0.2, 0.3, 0.5)
threshold_results <- do.call(rbind, lapply(names(models), function(m) {
  do.call(rbind, lapply(thresholds, function(t) {
    pred_t <- ifelse(models[[m]]$prob >= t, "Yes", "No")
    met <- round(classification_metrics(test_dat$Y, pred_t), 3)
    data.frame(Method = m, Threshold = t,
               Accuracy = met[["Accuracy"]],
               Sensitivity = met[["Sensitivity"]],
               Specificity = met[["Specificity"]],
               Precision = met[["Precision"]],
               F1 = met[["F1"]])
  }))
}))
cat("\nTest-set performance by probability threshold:\n")
print(threshold_results[threshold_results$Method == "Logistic extended", ])
write.csv(threshold_results, sprintf("classification_thresholds_%d.csv", year),
          row.names = FALSE)

solo_met <- classification_metrics(solo_test$Y, logit_ext_solo_pred)
solo_prob <- predict(logit_ext_solo, newdata = solo_test, type = "response")
solo_auc <- auc_manual(roc_values(solo_test$Y, solo_prob))
cat("\nSolo-account robustness (extended logistic):\n")
cat(sprintf("n test = %d, positives = %d\n", nrow(solo_test), sum(solo_test$Y == "Yes")))
print(round(c(solo_met, AUC = solo_auc), 3))
cat("Solo extended model, thresholds 0.2 and 0.3:\n")
for (t in c(0.2, 0.3)) {
  pred_t <- ifelse(solo_prob >= t, "Yes", "No")
  cat("threshold", t, ":\n")
  print(round(classification_metrics(solo_test$Y, pred_t), 3))
}

cat("\nBaseline logistic coefficients (odds ratios):\n")
print(round(exp(coef(logit_base)), 3))
cat("\nExtended logistic coefficients (odds ratios):\n")
print(round(exp(coef(logit_ext)), 3))
# Profile-likelihood CI computed once, reused for the print and the CSV.
ci_ext <- confint(logit_ext)
cat("\nExtended logistic 95% CI for odds ratios:\n")
print(round(exp(ci_ext), 3))

cat("\nPruned tree: CP =", best_cp, "leaves =",
    sum(pruned_tree$frame$var == "<leaf>"), "\n")
cat("\nRandom forest importance:\n")
print(round(importance(rf_fit), 1))

# ---- Output ----
write.csv(results, sprintf("classification_results_%d.csv", year), row.names = FALSE)
write.csv(data.frame(term = names(coef(logit_base)),
                     odds_ratio = exp(coef(logit_base))),
          sprintf("logit_baseline_or_%d.csv", year), row.names = FALSE)
write.csv(data.frame(term = names(coef(logit_ext)),
                     odds_ratio = exp(coef(logit_ext)),
                     ci_low = exp(ci_ext)[, 1],
                     ci_high = exp(ci_ext)[, 2]),
          sprintf("logit_extended_or_%d.csv", year), row.names = FALSE)

# Figures.
dir.create("report/figures", showWarnings = FALSE, recursive = TRUE)
png(sprintf("report/figures/roc_%d.png", year), width = 800, height = 700)
roc_base <- roc_values(test_dat$Y, prob_base)
roc_ext <- roc_values(test_dat$Y, prob_ext)
roc_tree <- roc_values(test_dat$Y, prob_tree)
roc_rf <- roc_values(test_dat$Y, prob_rf)
par(mfrow = c(2, 2))
plot(roc_base$FPR, roc_base$TPR, type = "l", lwd = 2, xlim = c(0, 1), ylim = c(0, 1),
     xlab = "False-positive rate", ylab = "True-positive rate",
     main = "Logistic baseline")
abline(0, 1, lty = 2)
grid()
plot(roc_ext$FPR, roc_ext$TPR, type = "l", lwd = 2, xlim = c(0, 1), ylim = c(0, 1),
     xlab = "False-positive rate", ylab = "True-positive rate",
     main = "Logistic extended")
abline(0, 1, lty = 2)
grid()
plot(roc_tree$FPR, roc_tree$TPR, type = "l", lwd = 2, xlim = c(0, 1), ylim = c(0, 1),
     xlab = "False-positive rate", ylab = "True-positive rate",
     main = "Decision tree")
abline(0, 1, lty = 2)
grid()
plot(roc_rf$FPR, roc_rf$TPR, type = "l", lwd = 2, xlim = c(0, 1), ylim = c(0, 1),
     xlab = "False-positive rate", ylab = "True-positive rate",
     main = "Random forest")
abline(0, 1, lty = 2)
grid()
par(mfrow = c(1, 1))
dev.off()

png(sprintf("report/figures/tree_%d.png", year), width = 1000, height = 700)
if (sum(pruned_tree$frame$var == "<leaf>") == 1) {
  plot.new()
  text(0.5, 0.5, sprintf(
    "Pruned decision tree: single root (no splits)\nCP = %.4f, 1-SE rule", best_cp),
    cex = 1.2)
} else {
  plot(pruned_tree, uniform = TRUE, margin = 0.1)
  text(pruned_tree, use.n = TRUE, all = TRUE, cex = 0.6)
}
dev.off()

png(sprintf("report/figures/rf_importance_%d.png", year), width = 800, height = 600)
varImpPlot(rf_fit, main = "Random forest variable importance")
dev.off()

cat(sprintf("\noutput results        : classification_results_%d.csv\n", year))
cat("figures               : report/figures/roc_", year, ".png, tree_", year,
    ".png, rf_importance_", year, ".png\n", sep = "")
