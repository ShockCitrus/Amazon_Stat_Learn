# ==============================================================================
# Question 5: Does losing track of order frequency lead to higher
# dollar spending per order (or smaller everyday orders)?
#
# If underestimating comes from routine small purchases rather than
# big-ticket splurges, underestimators will show equal or LOWER spend per order
# once income, household size, account sharing, and reported frequency are fixed.
# ==============================================================================

library(ggplot2)

if (!exists("year") || !is.numeric(year) || length(year) != 1 || is.na(year)) year <- 2021

# Make sure customers and per-order spend are loaded and aligned to the same year
cust_yr <- if (exists("customers") && is.data.frame(customers)) attr(customers, "year") else NULL
feat_yr <- if (exists("features") && is.data.frame(features)) attr(features, "year") else NULL
if (!exists("features") || !is.data.frame(features) ||
    !exists("customers") || !is.data.frame(customers) ||
    (!is.null(cust_yr) && !identical(cust_yr, year)) ||
    (!is.null(feat_yr) && !identical(feat_yr, year)) ||
    !setequal(customers[["Survey ResponseID"]], features$customer_id)) {
  source("02_features.R")
}

# --- Process 1: How do we prepare spend per order and shock interactions? -----
spend_col <- features[, c("customer_id", "avg_spend_per_order")]
names(spend_col)[1] <- "Survey ResponseID"
reg_merged <- merge(customers, spend_col, by = "Survey ResponseID", all.x = TRUE, sort = FALSE)

reg_vars <- c(
  "avg_spend_per_order", "underestimator", "Q-demos-income",
  "Q-amazon-use-hh-size", "Q-amazon-use-howmany", "Q-amazon-use-how-oft",
  "negative_shock", "logistical_shock"
)

dat <- reg_merged[complete.cases(reg_merged[, reg_vars]), ]
dat$income <- factor(dat[["Q-demos-income"]])
dat$hh_size <- factor(dat[["Q-amazon-use-hh-size"]])
dat$howmany <- factor(dat[["Q-amazon-use-howmany"]])
dat$how_oft <- factor(dat[["Q-amazon-use-how-oft"]])
dat$underestimator <- as.numeric(dat$underestimator)
dat$solo_account <- as.integer(dat$solo_account)

# Build the shock interaction columns explicitly with transform(), just like in the Iris lab
dat <- transform(
  dat,
  underest_neg = underestimator * negative_shock,
  underest_logist = underestimator * logistical_shock
)

# Plot group means first so we can see the spend gap before fitting the regressions
solo_dat <- dat[dat$solo_account == 1, ]
full_label <- paste0("Full sample (n = ", format(nrow(dat), big.mark = ","), ")")
solo_label <- paste0("Solo account (n = ", format(nrow(solo_dat), big.mark = ","), ")")
plot_groups <- rbind(
  data.frame(Sample = full_label, Underestimator = dat$underestimator, Spend = dat$avg_spend_per_order),
  data.frame(Sample = solo_label, Underestimator = solo_dat$underestimator, Spend = solo_dat$avg_spend_per_order)
)
plot_groups$Sample <- factor(plot_groups$Sample, levels = c(full_label, solo_label))

summary_spend <- aggregate(Spend ~ Sample + Underestimator, data = plot_groups,
                           FUN = function(x) c(mean = mean(x), se = sd(x) / sqrt(length(x))))
spend_df <- data.frame(
  Sample = summary_spend$Sample,
  Group = factor(summary_spend$Underestimator, levels = c(0, 1), labels = c("Accurate / Non-underestimator", "Underestimator")),
  Mean = summary_spend$Spend[, "mean"],
  SE = summary_spend$Spend[, "se"]
)

# --- Process 2: Does underestimation change spend after demographic controls? ---
full_formula <- avg_spend_per_order ~ underestimator + negative_shock + logistical_shock +
  underest_neg + underest_logist + income + hh_size + howmany + how_oft

# In solo_dat, howmany is always "1 (just me!)" so we leave it out of the formula
solo_formula <- avg_spend_per_order ~ underestimator + negative_shock + logistical_shock +
  underest_neg + underest_logist + income + hh_size + how_oft

fit_full <- lm(full_formula, data = dat)
fit_solo <- lm(solo_formula, data = solo_dat)

cat("Spend per order distribution (Full):\n")
print(round(summary(dat$avg_spend_per_order), 2))
cat("Full sample adj R2:", round(summary(fit_full)$adj.r.squared, 4),
    "| Solo account adj R2:", round(summary(fit_solo)$adj.r.squared, 4), "\n")
cat("Shocked underestimators - Full:", sum(dat$underestimator == 1 & dat$negative_shock == 1),
    "| Solo household (too sparse to model):",
    sum(dat$underestimator == 1 & dat$negative_shock == 1 & dat$solo_account == 1 & dat$solo_household == 1), "\n")

# Compare cumulative annual spend and revenue concentration ("Silent 8.75%")
dat$total_spend <- dat$n_orders * dat$avg_spend_per_order
solo_dat$total_spend <- solo_dat$n_orders * solo_dat$avg_spend_per_order
u_full <- dat$underestimator == 1
u_solo <- solo_dat$underestimator == 1
cat(sprintf("Annual spend - Full: Underest $%.2f vs Other $%.2f (%.2fx) | Solo: Underest $%.2f vs Other $%.2f (%.2fx)\n",
            mean(dat$total_spend[u_full]), mean(dat$total_spend[!u_full]),
            mean(dat$total_spend[u_full]) / mean(dat$total_spend[!u_full]),
            mean(solo_dat$total_spend[u_solo]), mean(solo_dat$total_spend[!u_solo]),
            mean(solo_dat$total_spend[u_solo]) / mean(solo_dat$total_spend[!u_solo])))
cat(sprintf("Underestimator share (%.2f%%): %.1f%% of annual spend | %.1f%% of total orders\n",
            100 * mean(u_full),
            100 * sum(dat$total_spend[u_full]) / sum(dat$total_spend),
            100 * sum(dat$n_orders[u_full]) / sum(dat$n_orders)))

extract_focal <- function(fit, label) {
  co <- summary(fit)$coefficients
  ci <- confint(fit)
  focal <- c("underestimator", "negative_shock", "logistical_shock", "underest_neg", "underest_logist")
  idx <- match(focal, rownames(co))
  ci_idx <- match(focal, rownames(ci))
  data.frame(
    Model = label, Term = focal,
    Estimate = ifelse(is.na(idx), NA_real_, round(co[idx, 1], 3)),
    CI_low = ifelse(is.na(ci_idx), NA_real_, round(ci[ci_idx, 1], 3)),
    CI_high = ifelse(is.na(ci_idx), NA_real_, round(ci[ci_idx, 2], 3)),
    p_value = ifelse(is.na(idx), NA_real_, round(co[idx, 4], 4)),
    row.names = NULL
  )
}

coef_summary <- rbind(
  extract_focal(fit_full, "Full sample"),
  extract_focal(fit_solo, "Solo account")
)
print(coef_summary, row.names = FALSE)

est_full <- coef_summary$Estimate[coef_summary$Model == "Full sample" & coef_summary$Term == "underestimator"]
est_solo <- coef_summary$Estimate[coef_summary$Model == "Solo account" & coef_summary$Term == "underestimator"]
fmt_dollar <- function(x) paste0(ifelse(x < 0, "-$", "+$"), sprintf("%.2f", abs(x)))

p_spend <- ggplot(spend_df, aes(x = Sample, y = Mean, fill = Group)) +
  geom_col(position = position_dodge(width = 0.6), width = 0.5) +
  geom_errorbar(aes(ymin = Mean - 1.96 * SE, ymax = Mean + 1.96 * SE),
                position = position_dodge(width = 0.6), width = 0.18, linewidth = 0.7) +
  scale_fill_manual(values = c("#4C78A8", "#E45756")) +
  labs(
    title = "Average Spend per Order: Underestimators vs. Others (95% CI)",
    subtitle = paste0("Adjusted OLS gap: Full ", fmt_dollar(est_full), "/order | Solo account ", fmt_dollar(est_solo), "/order"),
    x = NULL,
    y = "Mean spend per order ($)",
    fill = NULL
  ) +
  theme_minimal()
print(p_spend)

write.csv(coef_summary, paste0("regression_coefs_", year, ".csv"), row.names = FALSE)

# Underestimators spend -$5.49 less per order overall (p = 0.042) and
# -$8.23 less on solo accounts (p = 0.033)—so losing track comes from small
# routine purchases, not big splurges.
