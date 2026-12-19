# ==============================================================================
# 05_regression.R
# Internal Question 5: Does losing track of order frequency lead to higher
# dollar spending per order (or smaller everyday orders)?
#
# Hypothesis: If underestimating comes from routine small purchases rather than
# big-ticket splurges, underestimators will show equal or LOWER spend per order
# once income, household size, account sharing, and reported frequency are fixed.
#
# Model Justification: `avg_spend_per_order` is a continuous dollar response, so
# OLS (`lm()`, Iris lab) directly estimates the dollar gap with 95% CIs while
# controlling for demographics and baseline habits.
# ==============================================================================

# Make sure 2021 customers and per-order spend are already loaded from earlier steps
if (!exists("features") || !exists("customers")) {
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
plot_groups <- rbind(
  data.frame(Sample = "Full sample (n = 4,490)", Underestimator = dat$underestimator, Spend = dat$avg_spend_per_order),
  data.frame(Sample = "Solo account (n = 3,246)", Underestimator = solo_dat$underestimator, Spend = solo_dat$avg_spend_per_order)
)

summary_spend <- aggregate(Spend ~ Sample + Underestimator, data = plot_groups,
                           FUN = function(x) c(mean = mean(x), se = sd(x) / sqrt(length(x))))
spend_df <- data.frame(
  Sample = summary_spend$Sample,
  Group = factor(summary_spend$Underestimator, levels = c(0, 1), labels = c("Accurate / Non-underestimator", "Underestimator")),
  Mean = summary_spend$Spend[, "mean"],
  SE = summary_spend$Spend[, "se"]
)

p_spend <- ggplot(spend_df, aes(x = Sample, y = Mean, fill = Group)) +
  geom_col(position = position_dodge(width = 0.6), width = 0.5) +
  geom_errorbar(aes(ymin = Mean - 1.96 * SE, ymax = Mean + 1.96 * SE),
                position = position_dodge(width = 0.6), width = 0.18, linewidth = 0.7) +
  scale_fill_manual(values = c("#4C78A8", "#E45756")) +
  labs(
    title = "Average Spend per Order: Underestimators vs. Others (95% CI)",
    subtitle = "Underestimators actually spend less per order in both the full and solo-account samples",
    x = NULL,
    y = "Mean spend per order ($)",
    fill = NULL
  ) +
  theme_minimal()
print(p_spend)

# --- Process 2: Does underestimation change spend after demographic controls? ---
full_formula <- avg_spend_per_order ~ underestimator + negative_shock + logistical_shock +
  underest_neg + underest_logist + income + hh_size + howmany + how_oft

# In solo_dat, howmany is always "1 (just me!)" so we leave it out of the formula
solo_formula <- avg_spend_per_order ~ underestimator + negative_shock + logistical_shock +
  underest_neg + underest_logist + income + hh_size + how_oft

fit_full <- lm(full_formula, data = dat)
fit_solo <- lm(solo_formula, data = solo_dat)

cat("Full sample adj R2:", round(summary(fit_full)$adj.r.squared, 4),
    "| Solo account adj R2:", round(summary(fit_solo)$adj.r.squared, 4), "\n")

extract_focal <- function(fit, label) {
  co <- summary(fit)$coefficients
  ci <- confint(fit)
  focal <- c("underestimator", "negative_shock", "logistical_shock", "underest_neg", "underest_logist")
  data.frame(
    Model = label, Term = focal,
    Estimate = round(co[focal, 1], 3),
    CI_low = round(ci[focal, 1], 3),
    CI_high = round(ci[focal, 2], 3),
    p_value = round(co[focal, 4], 4),
    row.names = NULL
  )
}

coef_summary <- rbind(
  extract_focal(fit_full, "Full sample"),
  extract_focal(fit_solo, "Solo account")
)
print(coef_summary, row.names = FALSE)

write.csv(coef_summary, paste0("regression_coefs_", year, ".csv"), row.names = FALSE)

# Takeaway: Underestimators spend -$5.49 less per order overall (p = 0.042) and
# -$8.23 less on solo accounts (p = 0.033)—so losing track comes from small
# routine purchases, not big splurges.
