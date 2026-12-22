# ==============================================================================
# Question 4: Is underestimating mainly explained by account sharing,
# or do demographics, life shocks, and buying style still matter?
# ==============================================================================

library(ggplot2)

if (!exists("year") || !is.numeric(year) || length(year) != 1 || is.na(year)) year <- 2021
year <- as.integer(year)

# Make sure customers and factor scores are valid for this year (non-NULL integer
# year attributes and matching customer IDs); otherwise rebuild via 02_features.R.
stage_objects_valid <- function() {
  feat_ok <- exists("features") && is.data.frame(features) &&
    is.integer(attr(features, "year")) && identical(attr(features, "year"), year)
  cust_ok <- exists("customers") && is.data.frame(customers) &&
    is.integer(attr(customers, "year")) && identical(attr(customers, "year"), year)
  feat_ok && cust_ok && setequal(customers[["Survey ResponseID"]], features$customer_id)
}
if (!stage_objects_valid()) {
  source("02_features.R")
}
if (!stage_objects_valid()) {
  stop("04_classification.R: features/customers are missing, invalid, or do not match year ",
       year, " after sourcing 02_features.R.")
}

# --- Process 1: How do we build a leak-free classification sample? ------------------
feat_scores <- features[, c("customer_id", "factor1", "factor2")]
names(feat_scores)[1] <- "Survey ResponseID"
class_data <- merge(customers, feat_scores, by = "Survey ResponseID", all.x = TRUE, sort = FALSE)

model_vars <- c(
  "underestimator", "Q-amazon-use-howmany", "Q-amazon-use-hh-size",
  "Q-demos-age", "Q-demos-income", "Q-demos-education", "Q-demos-gender",
  "negative_shock", "logistical_shock",
  "current_smoker", "current_marijuana", "current_alcohol",
  "factor1", "factor2"
)

n_input <- nrow(class_data)
missing_under <- is.na(class_data$underestimator)
other_vars <- setdiff(model_vars, "underestimator")
missing_controls <- !missing_under & !complete.cases(class_data[, other_vars, drop = FALSE])
pct_input <- function(x) if (n_input == 0) 0 else round(100 * x / n_input, 1)
cat("Complete-case filtering (year ", year, "): ", n_input, " customers before filtering\n", sep = "")
cat("  Dropped - missing/undefined underestimator (includes '>10/month'): ",
    sum(missing_under), " (", pct_input(sum(missing_under)), "%)\n", sep = "")
cat("  Dropped - missing controls or factor scores: ",
    sum(missing_controls), " (", pct_input(sum(missing_controls)), "%)\n", sep = "")

dat <- class_data[complete.cases(class_data[, model_vars]), ]
if (nrow(dat) == 0) {
  stop("04_classification.R: no complete classification rows remain for year ", year, ".")
}
dat$Y <- factor(ifelse(dat$underestimator == 1, "Yes", "No"), levels = c("No", "Yes"))
dat$howmany <- factor(dat[["Q-amazon-use-howmany"]])
dat$hh_size <- factor(dat[["Q-amazon-use-hh-size"]])
dat$age <- factor(dat[["Q-demos-age"]])
dat$income <- factor(dat[["Q-demos-income"]])
dat$education <- factor(dat[["Q-demos-education"]])

# Very few people picked "Prefer not to say" for gender, so we basically
# merge with "Other" to avoid tiny cells
gender_raw <- dat[["Q-demos-gender"]]
dat$gender <- factor(ifelse(gender_raw == "Prefer not to say", "Other", gender_raw))

cat("Complete classification sample: n =", nrow(dat),
    "| Yes =", sum(dat$Y == "Yes"), paste0("(", round(100 * mean(dat$Y == "Yes"), 1), "%)"),
    "| No =", sum(dat$Y == "No"), paste0("(", round(100 * mean(dat$Y == "No"), 1), "%)\n"))

# Stratified 75/25 split keeps roughly the same underestimator rate in train and test
set.seed(16487)
train_index <- c()
for (cls in levels(dat$Y)) {
  cls_rows <- which(dat$Y == cls)
  train_index <- c(train_index, sample(cls_rows, size = floor(0.75 * length(cls_rows))))
}
train_dat <- dat[train_index, ]
test_dat <- dat[-train_index, ]
train_dat$Y <- droplevels(train_dat$Y)
test_dat$Y <- droplevels(test_dat$Y)
cat("Train:", nrow(train_dat), "| Test:", nrow(test_dat), "| Test positives:", sum(test_dat$Y == "Yes"), "\n")

# --- Process 2: Do Baseline vs. Extended Logistic models separate classes? ----
classification_metrics <- function(actual, predicted) {
  na_metrics <- c(Accuracy = NA_real_, Sensitivity = NA_real_, Specificity = NA_real_,
                  Precision = NA_real_, F1 = NA_real_)
  if (length(actual) == 0 || length(predicted) == 0) return(na_metrics)
  cm <- table(
    Actual = factor(actual, levels = c("No", "Yes")),
    Predicted = factor(predicted, levels = c("No", "Yes"))
  )
  if (sum(cm) == 0) return(na_metrics)
  tn <- cm[1, 1]; fp <- cm[1, 2]; fn <- cm[2, 1]; tp <- cm[2, 2]
  acc <- (tp + tn) / sum(cm)
  sens <- if ((tp + fn) == 0) NA_real_ else tp / (tp + fn)
  spec <- if ((tn + fp) == 0) NA_real_ else tn / (tn + fp)
  prec <- if ((tp + fp) == 0) NA_real_ else tp / (tp + fp)
  f1 <- if (is.na(prec) || is.na(sens)) NA_real_ else if ((prec + sens) == 0) 0 else 2 * prec * sens / (prec + sens)
  c(Accuracy = acc, Sensitivity = sens, Specificity = spec, Precision = prec, F1 = f1)
}

compute_roc <- function(actual, prob) {
  if (length(actual) == 0 || length(prob) == 0) return(NULL)
  actual_bin <- ifelse(actual == "Yes", 1, 0)
  if (sum(actual_bin == 1) == 0 || sum(actual_bin == 0) == 0) return(NULL)
  roc_t <- sort(unique(c(-Inf, prob, Inf)))
  fpr <- numeric(length(roc_t))
  tpr <- numeric(length(roc_t))
  for (i in seq_along(roc_t)) {
    pred_i <- ifelse(prob >= roc_t[i], 1, 0)
    tpr[i] <- sum(pred_i == 1 & actual_bin == 1) / sum(actual_bin == 1)
    fpr[i] <- sum(pred_i == 1 & actual_bin == 0) / sum(actual_bin == 0)
  }
  ord <- order(fpr, tpr)
  data.frame(FPR = fpr[ord], TPR = tpr[ord])
}

compute_auc <- function(roc_df) {
  if (is.null(roc_df) || !is.data.frame(roc_df) || nrow(roc_df) < 2) return(NA_real_)
  auc <- 0
  for (i in 1:(nrow(roc_df) - 1)) {
    auc <- auc + (roc_df$FPR[i + 1] - roc_df$FPR[i]) * (roc_df$TPR[i] + roc_df$TPR[i + 1]) / 2
  }
  auc
}

baseline_formula <- Y ~ howmany + hh_size + age + income + education + gender
extended_formula <- Y ~ howmany + hh_size + age + income + education + gender +
  negative_shock + logistical_shock + current_smoker + current_marijuana +
  current_alcohol + factor1 + factor2

logit_base <- glm(baseline_formula, data = train_dat, family = binomial)
logit_ext <- glm(extended_formula, data = train_dat, family = binomial)

prob_base <- predict(logit_base, newdata = test_dat, type = "response")
prob_ext <- predict(logit_ext, newdata = test_dat, type = "response")
pred_base <- ifelse(prob_base >= 0.5, "Yes", "No")
pred_ext <- ifelse(prob_ext >= 0.5, "Yes", "No")

# Refit extended model on solo accounts only (drop howmany since everyone here is "1 (just me!)")
solo_formula <- Y ~ hh_size + age + income + education + gender +
  negative_shock + logistical_shock + current_smoker + current_marijuana +
  current_alcohol + factor1 + factor2
solo_train <- train_dat[train_dat$howmany == "1 (just me!)", ]
solo_test <- test_dat[test_dat$howmany == "1 (just me!)", ]
solo_auc <- NA_real_
solo_prob <- NULL
logit_ext_solo <- NULL
solo_train_ok <- nrow(solo_train) > 0 &&
  any(solo_train$Y == "Yes") && any(solo_train$Y == "No")
solo_test_ok <- nrow(solo_test) > 0 &&
  any(solo_test$Y == "Yes") && any(solo_test$Y == "No")
if (!solo_train_ok || !solo_test_ok) {
  cat("Solo-account extended model skipped: solo_train rows =", nrow(solo_train),
      "| both classes in solo_train =", solo_train_ok,
      "| solo_test rows =", nrow(solo_test),
      "| both classes in solo_test =", solo_test_ok, "\n")
} else {
  logit_ext_solo <- tryCatch(
    glm(solo_formula, data = solo_train, family = binomial),
    error = function(e) {
      cat("Solo-account extended model failed:", conditionMessage(e), "\n")
      NULL
    }
  )
  if (!is.null(logit_ext_solo)) {
    solo_prob <- predict(logit_ext_solo, newdata = solo_test, type = "response")
  }
}

method_names <- c("Logistic baseline", "Logistic extended")
pred_list <- list(pred_base, pred_ext)
prob_list <- list(prob_base, prob_ext)

results <- data.frame()
for (i in seq_along(method_names)) {
  m <- classification_metrics(test_dat$Y, pred_list[[i]])
  auc_i <- compute_auc(compute_roc(test_dat$Y, prob_list[[i]]))
  results <- rbind(results, data.frame(
    Method = method_names[i], n_test = nrow(test_dat),
    Accuracy = round(m["Accuracy"], 3), Sensitivity = round(m["Sensitivity"], 3),
    Specificity = round(m["Specificity"], 3), Precision = round(m["Precision"], 3),
    F1 = round(m["F1"], 3), AUC = round(auc_i, 3), row.names = NULL
  ))
}
print(results, row.names = FALSE)

# --- Process 3: How do thresholds behave when positives are a minority? --------
# Exploratory/descriptive table only: evaluated on the single 75/25 test split and
# NOT used to select an operating cutoff. No cross-validation or validation split
# is performed. Default 0.5 often flags very few positives when positives are a
# minority; its accuracy is largely the majority-class ("No") rate.
thresholds <- c(0.1, 0.2, 0.3, 0.5)
threshold_results <- data.frame()
for (i in seq_along(method_names)) {
  for (t in thresholds) {
    pred_t <- ifelse(prob_list[[i]] >= t, "Yes", "No")
    m <- classification_metrics(test_dat$Y, pred_t)
    threshold_results <- rbind(threshold_results, data.frame(
      Method = method_names[i], Threshold = t,
      Accuracy = round(m["Accuracy"], 3), Sensitivity = round(m["Sensitivity"], 3),
      Specificity = round(m["Specificity"], 3), Precision = round(m["Precision"], 3),
      F1 = round(m["F1"], 3), row.names = NULL
    ))
  }
}
cat("Note: threshold table is descriptive on the single test split only and is NOT used to select a cutoff. With class imbalance, 0.5 accuracy is dominated by the majority class.\n")
print(threshold_results[threshold_results$Method == "Logistic extended", ], row.names = FALSE)

if (!is.null(solo_prob) && nrow(solo_test) > 0) {
  solo_auc <- compute_auc(compute_roc(solo_test$Y, solo_prob))
}

# --- Process 4: Which specific predictors drive the odds of underestimating? --
coef_ext <- coef(logit_ext)
na_ci <- matrix(NA_real_, nrow = length(coef_ext), ncol = 2,
                dimnames = list(names(coef_ext), c("2.5 %", "97.5 %")))
ci_ext <- tryCatch(
  as.matrix(exp(confint(logit_ext))),
  error = function(e) {
    cat("Note: could not compute confint(logit_ext) (", conditionMessage(e),
        "); confidence limits set to NA.\n", sep = "")
    na_ci
  }
)
if (nrow(ci_ext) != length(coef_ext) || ncol(ci_ext) < 2) {
  ci_ext <- na_ci
}
or_table <- data.frame(
  term = names(coef_ext),
  odds_ratio = exp(coef_ext),
  ci_low = as.numeric(ci_ext[, 1]),
  ci_high = as.numeric(ci_ext[, 2]),
  row.names = NULL
)

# Pick the main structural, shock, and style terms so the forest plot stays readable.
# Factor signs/order are arbitrary and depend on factor-analysis loadings, so plot
# labels use neutral dimension names rather than asserting directions.
key_terms <- c("howmany2", "howmany3", "howmany4+", "age35 - 44 years", "age65 and older",
               "negative_shock", "logistical_shock", "current_alcohol", "factor1", "factor2")
key_labels <- c(
  "Shared account: 2 users", "Shared account: 3 users", "Shared account: 4+ users",
  "Age: 35-44 vs 18-24", "Age: 65+ vs 18-24",
  "Negative shock", "Logistical shock", "Regular alcohol",
  "Factor 1 (price dimension)", "Factor 2 (basket-size/variety dimension)"
)
keep_idx <- key_terms %in% or_table$term
present_terms <- key_terms[keep_idx]
present_labels <- key_labels[keep_idx]

if (length(present_terms) == 0) {
  cat("No key terms found in the extended model; skipping odds-ratio plot and table.\n")
} else {
  or_plot_df <- or_table[or_table$term %in% present_terms, ]
  or_plot_df$Label <- factor(or_plot_df$term, levels = rev(present_terms), labels = rev(present_labels))

  p_or <- ggplot(or_plot_df, aes(x = Label, y = odds_ratio)) +
    geom_hline(yintercept = 1, linetype = "dashed", color = "grey50") +
    geom_errorbar(aes(ymin = ci_low, ymax = ci_high), width = 0.2, color = "#4C78A8", linewidth = 0.8) +
    geom_point(size = 3, color = "#4C78A8") +
    coord_flip() +
    labs(
      title = "Key Odds Ratios in Extended Logistic Regression (95% CI)",
      subtitle = "Observational odds ratios from the extended logistic model (associations, not causal effects)",
      x = NULL,
      y = "Odds ratio (exp(beta))"
    ) +
    theme_minimal()
  print(p_or)

  key_or_print <- or_plot_df[, c("Label", "odds_ratio", "ci_low", "ci_high")]
  key_or_print[, 2:4] <- round(key_or_print[, 2:4], 3)
  print(key_or_print, row.names = FALSE)
}
cat("Solo-account Extended AUC:", round(solo_auc, 3), "\n")

write.csv(results, paste0("classification_results_", year, ".csv"), row.names = FALSE)
write.csv(threshold_results, paste0("classification_thresholds_", year, ".csv"), row.names = FALSE)
write.csv(data.frame(term = names(coef(logit_base)), odds_ratio = exp(coef(logit_base))),
          paste0("logit_baseline_or_", year, ".csv"), row.names = FALSE)
write.csv(or_table, paste0("logit_extended_or_", year, ".csv"), row.names = FALSE)

# Estimates are computed and printed above and are observational associations,
# not causal effects. Solo-account discrimination (AUC printed above) is modest;
# see the threshold table for its class-imbalance caveats.
