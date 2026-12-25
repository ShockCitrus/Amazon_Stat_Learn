#!/usr/bin/env Rscript
# Rebuild the report figures from the pipeline outputs in the repository root.
# Run after: Rscript amazon_analysis.R
# Usage: Rscript report/make_figures.R

suppressPackageStartupMessages(library(ggplot2))

if (!file.exists("customers_2021.csv") || !file.exists("features_2021.csv")) {
  stop("Run the analysis pipeline first (Rscript amazon_analysis.R) from the repository root.")
}

dir.create("report/figures", recursive = TRUE, showWarnings = FALSE)
fig_dir <- "report/figures"

feature_vars <- c(
  "avg_spend_per_order", "items_per_order", "categories_per_order",
  "avg_item_price", "sd_item_price", "pct_cheap_items"
)

customers <- read.csv("customers_2021.csv", check.names = FALSE, stringsAsFactors = FALSE)
features <- read.csv("features_2021.csv", check.names = FALSE, stringsAsFactors = FALSE)
profiles <- read.csv("cluster_profiles_2021.csv", check.names = FALSE, stringsAsFactors = FALSE)
shares <- read.csv("cluster_shares_2021.csv", check.names = FALSE, stringsAsFactors = FALSE)
clusters <- read.csv("clusters_2021.csv", check.names = FALSE, stringsAsFactors = FALSE)
robust_table <- read.csv("robustness_2022.csv", check.names = FALSE, stringsAsFactors = FALSE)

# ---- Figure 1: actual monthly orders vs self-reported frequency --------------
plot_df <- customers
plot_df$reported_often <- factor(
  plot_df$reported_often,
  levels = c("Less than 5 times per month", "5 - 10 times per month",
             "More than 10 times per month")
)
p1 <- ggplot(plot_df, aes(x = orders_per_month)) +
  geom_histogram(binwidth = 0.5, boundary = 0, closed = "right",
                 fill = "#4C78A8", color = "white") +
  geom_vline(data = data.frame(
    reported_often = factor(c("Less than 5 times per month", "5 - 10 times per month"),
                            levels = levels(plot_df$reported_often)),
    cutoff = c(5, 10)
  ), aes(xintercept = cutoff), linetype = "dashed", color = "#E45756", linewidth = 0.9) +
  facet_wrap(~ reported_often, ncol = 1, scales = "free_y") +
  coord_cartesian(xlim = c(0, 20)) +
  labs(
    title = "Actual monthly orders vs. self-reported frequency (2021)",
    subtitle = "Dashed red lines mark the upper bound where customers become underestimators",
    x = "Actual orders per month (n_orders / 12)",
    y = "Number of customers"
  ) +
  theme_minimal(base_size = 10)
ggsave(file.path(fig_dir, "fig1_orders_frequency_2021.png"), p1,
       width = 7.2, height = 4.4, dpi = 200, bg = "white")

# ---- Figure 2: factor loadings ------------------------------------------------
features_complete <- features[complete.cases(features[, feature_vars]), ]
X <- scale(as.matrix(features_complete[, feature_vars]))
fa2 <- factanal(X, factors = 2, rotation = "varimax", scores = "regression")
load_mat <- unclass(fa2$loadings)
load_df <- data.frame(
  Feature = rep(rownames(load_mat), times = 2),
  Factor = rep(c("Factor 1: Price & Spend Level (41.6%)",
                 "Factor 2: Basket Size & Variety (35.9%)"), each = nrow(load_mat)),
  Loading = c(load_mat[, 1], load_mat[, 2])
)
load_df$Feature <- factor(load_df$Feature,
                          levels = rev(feature_vars))
p2 <- ggplot(load_df, aes(x = Loading, y = Feature, fill = Loading >= 0)) +
  geom_col(width = 0.65) +
  geom_vline(xintercept = 0, color = "grey40", linewidth = 0.3) +
  facet_wrap(~ Factor, nrow = 1) +
  scale_fill_manual(values = c(`TRUE` = "#4C78A8", `FALSE` = "#E45756"), guide = "none") +
  labs(
    title = "Varimax Factor Loadings of Shopping-Style Features",
    x = "Factor loading",
    y = NULL
  ) +
  theme_minimal(base_size = 10)
ggsave(file.path(fig_dir, "fig2_factor_loadings_2021.png"), p2,
       width = 8.0, height = 4.0, dpi = 200, bg = "white")

# ---- Figure 3: elbow plot -----------------------------------------------------
clust_data <- merge(
  features,
  customers[, c("Survey ResponseID", "n_orders", "underestimator",
                "solo_account", "solo_household")],
  by.x = "customer_id", by.y = "Survey ResponseID", all.x = TRUE, sort = FALSE
)
clust_data <- clust_data[complete.cases(clust_data[, feature_vars]), ]
clust_data$cluster <- clusters$cluster[match(clust_data$customer_id, clusters$customer_id)]
if (any(is.na(clust_data$cluster))) stop("clusters_2021.csv does not cover all complete feature rows.")
X_scaled <- scale(as.matrix(clust_data[, feature_vars]))
set.seed(16487)
wcss <- numeric(6)
for (k in 1:6) wcss[k] <- kmeans(X_scaled, centers = k, nstart = 25)$tot.withinss
elbow_df <- data.frame(K = 1:6, WCSS = wcss)
p3 <- ggplot(elbow_df, aes(x = K, y = WCSS)) +
  geom_line(color = "#4C78A8", linewidth = 1) +
  geom_point(size = 3, color = "#4C78A8") +
  scale_x_continuous(breaks = 1:6) +
  labs(
    title = "K-means Elbow Plot on Standardized Buying Features",
    subtitle = "K = 3 chosen for interpretability (silhouette K=2: 0.488; K=3: 0.475)",
    x = "Number of clusters (K)",
    y = "Total within-cluster sum of squares"
  ) +
  theme_minimal(base_size = 10)
ggsave(file.path(fig_dir, "fig3_elbow_2021.png"), p3,
       width = 6.4, height = 4.2, dpi = 200, bg = "white")

# ---- Figure 4: clusters projected onto PC1 and PC2 ---------------------------
# Dynamic labels identical in spirit to stage 3.
high_ticket_id <- profiles$cluster[which.max(profiles$avg_item_price)]
rem <- profiles[profiles$cluster != high_ticket_id, ]
high_var_id <- rem$cluster[which.max(rem$items_per_order)]
routine_id <- setdiff(profiles$cluster, c(high_ticket_id, high_var_id))
profile_map <- setNames(
  c(paste0("High-ticket (cluster ", high_ticket_id, ")"),
    paste0("High-variety cheap (cluster ", high_var_id, ")"),
    paste0("Routine low-ticket (cluster ", routine_id, ")")),
  as.character(c(high_ticket_id, high_var_id, routine_id))
)
pca <- prcomp(X_scaled, center = FALSE, scale. = FALSE)
pca_df <- data.frame(
  PC1 = pca$x[, 1], PC2 = pca$x[, 2],
  Cluster = as.character(clust_data$cluster)
)
pca_df$Profile <- factor(profile_map[pca_df$Cluster],
                         levels = c(profile_map[as.character(high_ticket_id)],
                                    profile_map[as.character(high_var_id)],
                                    profile_map[as.character(routine_id)]))
p4 <- ggplot(pca_df, aes(x = PC1, y = PC2, color = Profile)) +
  geom_point(alpha = 0.35, size = 0.5) +
  scale_color_manual(values = setNames(c("#E45756", "#54A24B", "#4C78A8"),
                                       levels(pca_df$Profile))) +
  labs(
    title = "K-means Clusters (K = 3) Projected onto PC1 and PC2",
    subtitle = "PCA projection of the six standardized features (visualization only)",
    x = "PC1", y = "PC2", color = NULL
  ) +
  theme_minimal(base_size = 10) +
  guides(color = guide_legend(override.aes = list(alpha = 1, size = 3))) +
  theme(legend.position = "bottom")
ggsave(file.path(fig_dir, "fig4_clusters_pca_2021.png"), p4,
       width = 6.8, height = 4.6, dpi = 200, bg = "white")

# ---- Figure 5: underestimator rate by cluster and sample ---------------------
shares$Profile <- profile_map[as.character(shares$Cluster)]
share_levels <- c(profile_map[as.character(high_ticket_id)],
                  profile_map[as.character(high_var_id)],
                  profile_map[as.character(routine_id)])
shares$Profile <- factor(shares$Profile, levels = share_levels)
shares$SampleLabel <- factor(
  shares$Sample,
  levels = c("Full", "Solo_account", "Solo_account_household"),
  labels = c("Full sample", "Solo account", "Solo account + household")
)
p5 <- ggplot(shares, aes(x = Profile, y = 100 * UnderestimatorShare,
                         color = SampleLabel)) +
  geom_point(position = position_dodge(width = 0.4), size = 2.6) +
  geom_errorbar(aes(ymin = 100 * Lower, ymax = 100 * Upper),
                position = position_dodge(width = 0.4), width = 0.2, linewidth = 0.8) +
  scale_color_manual(values = c("Full sample" = "#E45756",
                                "Solo account" = "#54A24B",
                                "Solo account + household" = "#4C78A8")) +
  labs(
    title = "Underestimator Rate by Buying Style (with 95% Bootstrap CIs)",
    subtitle = "High-ticket: 1.7% vs other profiles: 9.2%-9.3% (full sample)",
    x = NULL, y = "Underestimators (%)", color = NULL
  ) +
  ylim(0, NA) +
  theme_minimal(base_size = 10) +
  theme(axis.text.x = element_text(size = 7.5), legend.position = "bottom")
ggsave(file.path(fig_dir, "fig5_cluster_shares_2021.png"), p5,
       width = 7.2, height = 4.2, dpi = 200, bg = "white")

# ---- Figure 6: ROC curves -----------------------------------------------------
model_vars <- c(
  "underestimator", "Q-amazon-use-howmany", "Q-amazon-use-hh-size",
  "Q-demos-age", "Q-demos-income", "Q-demos-education", "Q-demos-gender",
  "negative_shock", "logistical_shock",
  "current_smoker", "current_marijuana", "current_alcohol",
  "factor1", "factor2"
)
feat_scores <- features[, c("customer_id", "factor1", "factor2")]
names(feat_scores)[1] <- "Survey ResponseID"
class_data <- merge(customers, feat_scores, by = "Survey ResponseID",
                    all.x = TRUE, sort = FALSE)
dat <- class_data[complete.cases(class_data[, model_vars]), ]
dat$Y <- factor(ifelse(dat$underestimator == 1, "Yes", "No"), levels = c("No", "Yes"))
dat$howmany <- factor(dat[["Q-amazon-use-howmany"]])
dat$hh_size <- factor(dat[["Q-amazon-use-hh-size"]])
dat$age <- factor(dat[["Q-demos-age"]])
dat$income <- factor(dat[["Q-demos-income"]])
dat$education <- factor(dat[["Q-demos-education"]])
gender_raw <- dat[["Q-demos-gender"]]
dat$gender <- factor(ifelse(gender_raw == "Prefer not to say", "Other", gender_raw))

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

baseline_formula <- Y ~ howmany + hh_size + age + income + education + gender
extended_formula <- Y ~ howmany + hh_size + age + income + education + gender +
  negative_shock + logistical_shock + current_smoker + current_marijuana +
  current_alcohol + factor1 + factor2
logit_base <- glm(baseline_formula, data = train_dat, family = binomial)
logit_ext <- glm(extended_formula, data = train_dat, family = binomial)
prob_base <- predict(logit_base, newdata = test_dat, type = "response")
prob_ext <- predict(logit_ext, newdata = test_dat, type = "response")

compute_roc <- function(actual, prob) {
  actual_bin <- ifelse(actual == "Yes", 1, 0)
  roc_t <- sort(unique(c(-Inf, prob, Inf)))
  fpr <- tpr <- numeric(length(roc_t))
  for (i in seq_along(roc_t)) {
    pred_i <- ifelse(prob >= roc_t[i], 1, 0)
    tpr[i] <- sum(pred_i == 1 & actual_bin == 1) / sum(actual_bin == 1)
    fpr[i] <- sum(pred_i == 1 & actual_bin == 0) / sum(actual_bin == 0)
  }
  ord <- order(fpr, tpr)
  data.frame(FPR = fpr[ord], TPR = tpr[ord])
}
compute_auc <- function(roc_df) {
  auc <- 0
  for (i in 1:(nrow(roc_df) - 1)) {
    auc <- auc + (roc_df$FPR[i + 1] - roc_df$FPR[i]) *
      (roc_df$TPR[i] + roc_df$TPR[i + 1]) / 2
  }
  auc
}
roc_base <- compute_roc(test_dat$Y, prob_base)
roc_ext <- compute_roc(test_dat$Y, prob_ext)
auc_base <- compute_auc(roc_base)
auc_ext <- compute_auc(roc_ext)
roc_df <- rbind(
  data.frame(roc_base, Model = sprintf("Baseline logistic (AUC = %.3f)", auc_base)),
  data.frame(roc_ext, Model = sprintf("Extended logistic (AUC = %.3f)", auc_ext))
)
p6 <- ggplot(roc_df, aes(x = FPR, y = TPR, color = Model)) +
  geom_abline(slope = 1, intercept = 0, linetype = "dotted", color = "grey50") +
  geom_line(linewidth = 0.9) +
  coord_equal() +
  scale_color_manual(values = c("#4C78A8", "#E45756")) +
  labs(
    title = "ROC Curves for Predicting Amazon Underestimators",
    subtitle = "Single stratified 75/25 test split (n = 1,088; 97 positives)",
    x = "False-positive rate (1 - Specificity)",
    y = "True-positive rate (Sensitivity)",
    color = NULL
  ) +
  theme_minimal(base_size = 10) +
  theme(legend.position = "bottom")
ggsave(file.path(fig_dir, "fig6_roc_2021.png"), p6,
       width = 6.2, height = 5.2, dpi = 200, bg = "white")

# ---- Figure 7: odds ratios (extended logistic model) -------------------------
or_table <- read.csv("logit_extended_or_2021.csv", check.names = FALSE, stringsAsFactors = FALSE)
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
or_plot_df <- or_table[or_table$term %in% present_terms, ]
or_plot_df$Label <- factor(or_plot_df$term, levels = rev(present_terms),
                           labels = rev(present_labels))
p7 <- ggplot(or_plot_df, aes(x = Label, y = odds_ratio)) +
  geom_hline(yintercept = 1, linetype = "dashed", color = "grey50") +
  geom_errorbar(aes(ymin = ci_low, ymax = ci_high), width = 0.2,
                color = "#4C78A8", linewidth = 0.8) +
  geom_point(size = 3, color = "#4C78A8") +
  coord_flip() +
  labs(
    title = "Key Odds Ratios in Extended Logistic Regression (95% CI)",
    subtitle = "Observational associations, not causal effects",
    x = NULL, y = "Odds ratio (exp(beta))"
  ) +
  theme_minimal(base_size = 10)
ggsave(file.path(fig_dir, "fig7_odds_ratios_2021.png"), p7,
       width = 7.4, height = 4.8, dpi = 200, bg = "white")

# ---- Figure 8: unadjusted mean spend per order --------------------------------
spend_col <- features[, c("customer_id", "avg_spend_per_order")]
names(spend_col)[1] <- "Survey ResponseID"
reg_merged <- merge(customers, spend_col, by = "Survey ResponseID",
                    all.x = TRUE, sort = FALSE)
reg_vars <- c(
  "avg_spend_per_order", "underestimator", "Q-demos-income",
  "Q-amazon-use-hh-size", "Q-amazon-use-howmany", "Q-amazon-use-how-oft",
  "negative_shock", "logistical_shock", "solo_account", "solo_household"
)
cov_vars <- setdiff(reg_vars, "underestimator")
miss_under <- is.na(reg_merged$underestimator)
miss_cov <- !complete.cases(reg_merged[, cov_vars])
reg_dat <- reg_merged[!miss_under & !miss_cov, ]
reg_dat$underestimator <- as.numeric(reg_dat$underestimator)
reg_dat$solo_account <- as.integer(reg_dat$solo_account)
solo_dat <- reg_dat[reg_dat$solo_account == 1, ]
full_label <- paste0("Full sample (n = ", format(nrow(reg_dat), big.mark = ","), ")")
solo_label <- paste0("Solo account (n = ", format(nrow(solo_dat), big.mark = ","), ")")
plot_groups <- rbind(
  data.frame(Sample = full_label, Underestimator = reg_dat$underestimator,
             Spend = reg_dat$avg_spend_per_order),
  data.frame(Sample = solo_label, Underestimator = solo_dat$underestimator,
             Spend = solo_dat$avg_spend_per_order)
)
plot_groups$Sample <- factor(plot_groups$Sample, levels = c(full_label, solo_label))
se_or_na <- function(x) if (length(x) < 2) NA_real_ else sd(x) / sqrt(length(x))
summary_spend <- aggregate(Spend ~ Sample + Underestimator, data = plot_groups,
                           FUN = function(x) c(mean = mean(x), se = se_or_na(x)))
spend_df <- data.frame(
  Sample = summary_spend$Sample,
  Group = factor(summary_spend$Underestimator, levels = c(0, 1),
                 labels = c("Non-underestimator", "Underestimator")),
  Mean = summary_spend$Spend[, "mean"],
  SE = summary_spend$Spend[, "se"]
)
p8 <- ggplot(spend_df, aes(x = Sample, y = Mean, fill = Group)) +
  geom_col(position = position_dodge(width = 0.6), width = 0.5) +
  geom_errorbar(aes(ymin = Mean - 1.96 * SE, ymax = Mean + 1.96 * SE),
                position = position_dodge(width = 0.6), width = 0.18, linewidth = 0.7) +
  scale_fill_manual(values = c("#4C78A8", "#E45756")) +
  labs(
    title = "Average Spend per Order: Unadjusted Group Means (95% CI)",
    subtitle = "Observational, unadjusted means; regression adjusts for controls",
    x = NULL, y = "Mean spend per order ($)", fill = NULL
  ) +
  theme_minimal(base_size = 10) +
  theme(legend.position = "bottom")
ggsave(file.path(fig_dir, "fig8_spend_means_2021.png"), p8,
       width = 7.0, height = 4.4, dpi = 200, bg = "white")

# ---- Figure 9: 2021 vs 2022 underestimator prevalence ------------------------
robust_plot_df <- data.frame(
  Year = factor(rep(c(2021, 2022), each = 3)),
  Subset = factor(
    rep(c("Full sample", "Solo account", "Solo account + household"), 2),
    levels = c("Full sample", "Solo account", "Solo account + household")
  ),
  Pct = c(
    robust_table$UnderestimatorPct[1],
    robust_table$SoloAccountUnderestPct[1],
    robust_table$SoloHouseholdUnderestPct[1],
    robust_table$UnderestimatorPct[2],
    robust_table$SoloAccountUnderestPct[2],
    robust_table$SoloHouseholdUnderestPct[2]
  )
)
p9 <- ggplot(robust_plot_df, aes(x = Subset, y = Pct, fill = Year)) +
  geom_col(position = position_dodge(width = 0.6), width = 0.5) +
  scale_fill_manual(values = c("#4C78A8", "#72B7B2")) +
  labs(
    title = "Underestimator Prevalence: 2021 vs. 2022 Order-Rate Check",
    subtitle = "Descriptive prevalence using the same fixed survey self-report (no survey timestamp)",
    x = NULL, y = "Underestimators (%)", fill = "Year"
  ) +
  theme_minimal(base_size = 10) +
  theme(legend.position = "bottom")
ggsave(file.path(fig_dir, "fig9_robustness_2022.png"), p9,
       width = 7.0, height = 4.4, dpi = 200, bg = "white")

cat("Wrote figures to", fig_dir, "\n")
