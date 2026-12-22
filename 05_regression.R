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
year <- as.integer(year)

# Make sure customers and per-order spend are loaded and aligned to the same year.
# The stage guard requires BOTH data frames, a non-NULL year attribute on each that
# matches `year`, and identical customer IDs before we trust what is in memory.
year_attr_ok <- function(x, yr) {
  if (!is.data.frame(x)) return(FALSE)
  y <- attr(x, "year")
  !is.null(y) && length(y) == 1 && !is.na(y) && as.integer(y) == yr
}

stage_ok <- function() {
  exists("customers") && exists("features") &&
    year_attr_ok(customers, year) && year_attr_ok(features, year) &&
    nrow(customers) > 0 && nrow(features) > 0 &&
    setequal(customers[["Survey ResponseID"]], features$customer_id)
}

if (!stage_ok()) {
  message("Features/customers for ", year, " missing or misaligned; running 02_features.R ...")
  source("02_features.R")
}
if (!stage_ok()) {
  stop("Could not build aligned `features` and `customers` for year ", year,
       ". Run 02_features.R manually and check its output.", call. = FALSE)
}

# --- Process 1: How do we prepare spend per order and shock interactions? -----
spend_col <- features[, c("customer_id", "avg_spend_per_order")]
names(spend_col)[1] <- "Survey ResponseID"
reg_merged <- merge(customers, spend_col, by = "Survey ResponseID", all.x = TRUE, sort = FALSE)

# solo_account / solo_household are derived from two columns that are already
# covariates below, so listing them here makes the complete-case rule explicit
# without dropping any extra customers (they cannot be NA when both are present).
reg_vars <- c(
  "avg_spend_per_order", "underestimator", "Q-demos-income",
  "Q-amazon-use-hh-size", "Q-amazon-use-howmany", "Q-amazon-use-how-oft",
  "negative_shock", "logistical_shock", "solo_account", "solo_household"
)

# Complete-case transparency: report the two drop reasons separately instead of
# silently shrinking the sample. `underestimator` is NA for "More than 10 times
# per month" (no upper bound), which is a design exclusion, not a missing value.
cov_vars <- setdiff(reg_vars, "underestimator")
miss_under <- is.na(reg_merged$underestimator)
miss_cov <- !complete.cases(reg_merged[, cov_vars])
n_drop_under <- sum(miss_under)
n_drop_cov <- sum(!miss_under & miss_cov)

dat <- reg_merged[!miss_under & !miss_cov, ]

cat(sprintf(
  "Complete-case filter (%d customers before filtering): %d dropped for missing/undefined underestimator (includes the '>10 times per month' bracket, kept NA by design); %d dropped for missing covariates (income, household size, howmany, reported frequency, shock flags, spend per order); %d retained.\n",
  nrow(reg_merged), n_drop_under, n_drop_cov, nrow(dat)
))

if (nrow(dat) == 0) {
  stop("No complete cases for the spend-per-order regression in ", year,
       "; check the survey columns and feature inputs.", call. = FALSE)
}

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
if (nrow(solo_dat) == 0) {
  stop("No complete-case solo-account customers in ", year,
       "; the solo-account model cannot be estimated.", call. = FALSE)
}

cat(sprintf("Regression samples: full n = %s | solo-account n = %s\n",
            format(nrow(dat), big.mark = ","), format(nrow(solo_dat), big.mark = ",")))

full_label <- paste0("Full sample (n = ", format(nrow(dat), big.mark = ","), ")")
solo_label <- paste0("Solo account (n = ", format(nrow(solo_dat), big.mark = ","), ")")
plot_groups <- rbind(
  data.frame(Sample = full_label, Underestimator = dat$underestimator, Spend = dat$avg_spend_per_order),
  data.frame(Sample = solo_label, Underestimator = solo_dat$underestimator, Spend = solo_dat$avg_spend_per_order)
)
plot_groups$Sample <- factor(plot_groups$Sample, levels = c(full_label, solo_label))

# sd() is NA for a single observation, so return NA instead of a misleading SE
se_or_na <- function(x) {
  if (length(x) < 2) return(NA_real_)
  sd(x) / sqrt(length(x))
}

summary_spend <- aggregate(Spend ~ Sample + Underestimator, data = plot_groups,
                           FUN = function(x) c(mean = mean(x), se = se_or_na(x)))
spend_df <- data.frame(
  Sample = summary_spend$Sample,
  Group = factor(summary_spend$Underestimator, levels = c(0, 1),
                 labels = c("Non-underestimator", "Underestimator")),
  Mean = summary_spend$Spend[, "mean"],
  SE = summary_spend$Spend[, "se"]
)

# --- Process 2: Does underestimation change spend after demographic controls? ---
full_formula <- avg_spend_per_order ~ underestimator + negative_shock + logistical_shock +
  underest_neg + underest_logist + income + hh_size + howmany + how_oft

# In solo_dat, howmany is always "1 (just me!)" so we leave it out of the formula
solo_formula <- avg_spend_per_order ~ underestimator + negative_shock + logistical_shock +
  underest_neg + underest_logist + income + hh_size + how_oft

# `how_oft` is the self-reported frequency bracket, kept as a control so the
# underestimator coefficient compares customers inside the same reported bracket.
# Because the ">10 times per month" bracket has an undefined underestimator and is
# dropped above, it has two levels in this sample. All factors (income, hh_size,
# howmany, how_oft) use R's default alphabetical reference level; we leave them as
# is and read the focal coefficients relative to those references.
fit_full <- lm(full_formula, data = dat)
fit_solo <- lm(solo_formula, data = solo_dat)

cat("Spend per order distribution (Full):\n")
print(round(summary(dat$avg_spend_per_order), 2))
cat("Full sample adj R2:", round(summary(fit_full)$adj.r.squared, 4),
    "| Solo account adj R2:", round(summary(fit_solo)$adj.r.squared, 4), "\n")

# Counts for the shock interaction cells. The solo-household (single-person
# household) model is intentionally out of scope: it is a proposal extension that
# was not implemented, and this is a small interaction cell (negative-shock
# underestimators in solo-account + solo-household), not a modelling sample.
cat("Shocked underestimators - Full:",
    sum(dat$underestimator == 1 & dat$negative_shock == 1, na.rm = TRUE),
    "| Small interaction cell (negative shock, underestimator, solo account + solo household):",
    sum(dat$underestimator == 1 & dat$negative_shock == 1 &
          dat$solo_account == 1 & dat$solo_household == 1, na.rm = TRUE), "\n")

# Descriptive (unadjusted) annual spend and revenue concentration
dat$total_spend <- dat$n_orders * dat$avg_spend_per_order
solo_dat$total_spend <- solo_dat$n_orders * solo_dat$avg_spend_per_order
u_full <- dat$underestimator == 1
u_solo <- solo_dat$underestimator == 1

# Guard every ratio: both groups must be non-empty and the denominator must be
# positive, otherwise the ratio is NaN and the comparison is not meaningful.
spend_ratio <- function(num, den) {
  if (!is.finite(num) || !is.finite(den) || den <= 0) return(NA_real_)
  num / den
}

if (any(u_full) && any(!u_full)) {
  m_u <- mean(dat$total_spend[u_full], na.rm = TRUE)
  m_o <- mean(dat$total_spend[!u_full], na.rm = TRUE)
  cat(sprintf("Annual spend (descriptive, unadjusted) - Full: Underest $%.2f vs Other $%.2f (%.2fx)\n",
              m_u, m_o, spend_ratio(m_u, m_o)))
} else {
  cat("Annual spend comparison (Full) skipped: both underestimator and non-underestimator groups required.\n")
}

if (any(u_solo) && any(!u_solo)) {
  m_u <- mean(solo_dat$total_spend[u_solo], na.rm = TRUE)
  m_o <- mean(solo_dat$total_spend[!u_solo], na.rm = TRUE)
  cat(sprintf("Annual spend (descriptive, unadjusted) - Solo account: Underest $%.2f vs Other $%.2f (%.2fx)\n",
              m_u, m_o, spend_ratio(m_u, m_o)))
} else {
  cat("Annual spend comparison (Solo account) skipped: both underestimator and non-underestimator groups required.\n")
}

total_spend_all <- sum(dat$total_spend, na.rm = TRUE)
total_orders_all <- sum(dat$n_orders, na.rm = TRUE)
if (any(u_full) && total_spend_all > 0 && total_orders_all > 0) {
  cat(sprintf("Underestimator share of this sample (%.2f%% of customers): %.1f%% of annual spend | %.1f%% of total orders\n",
              100 * mean(u_full),
              100 * sum(dat$total_spend[u_full], na.rm = TRUE) / total_spend_all,
              100 * sum(dat$n_orders[u_full], na.rm = TRUE) / total_orders_all))
} else {
  cat("Underestimator share of annual spend/orders skipped: both groups and positive totals required.\n")
}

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

if (nrow(spend_df) > 0) {
  p_spend <- ggplot(spend_df, aes(x = Sample, y = Mean, fill = Group)) +
    geom_col(position = position_dodge(width = 0.6), width = 0.5) +
    scale_fill_manual(values = c("#4C78A8", "#E45756")) +
    labs(
      title = "Average Spend per Order by Group: Unadjusted Means (95% CI)",
      subtitle = "Unadjusted group means with normal-approximation 95% error bars",
      x = NULL,
      y = "Mean spend per order ($)",
      fill = NULL
    ) +
    theme_minimal()
  # Only draw error bars where a standard error could be computed
  if (any(!is.na(spend_df$SE))) {
    p_spend <- p_spend +
      geom_errorbar(
        data = spend_df[!is.na(spend_df$SE), ],
        aes(ymin = Mean - 1.96 * SE, ymax = Mean + 1.96 * SE),
        position = position_dodge(width = 0.6), width = 0.18, linewidth = 0.7
      )
  }
  print(p_spend)
} else {
  message("Spend-per-order plot skipped: no group means available.")
}

write.csv(coef_summary, paste0("regression_coefs_", year, ".csv"), row.names = FALSE)

# Reading the printed estimates: these are observational associations, not causal
# effects. The demographic factors and `how_oft` are controls, and the low adjusted
# R2 means most of the variation in spend per order is unexplained. Spend per order
# is right-skewed, so a log-transformed outcome would be a reasonable sensitivity
# check (not implemented here). A negative underestimator coefficient should not be
# read as a mechanism for why people lose track of their orders.
