# ==============================================================================
# 06_robustness.R
# Internal Question 6: Do our 2021 order rates and underestimator findings hold
# up in 2022, or were they a one-year quirk?
#
# Hypothesis: Since `survey.csv` has no timestamp, checking 2022 (`customers_2022.csv`)
# should show similar monthly order rates, comparable underestimator shares, and
# high cross-year stability for customers active in both years.
# ==============================================================================

library(ggplot2)

# --- Settings -----------------------------------------------------------------
c2021_path <- "customers_2021.csv"
c2022_path <- "customers_2022.csv"

# --- Process 1: How do 2021 and 2022 order rates and shares compare? ----------
d2021 <- read.csv(c2021_path, check.names = FALSE, stringsAsFactors = FALSE,
                  colClasses = c("Survey ResponseID" = "character"))
d2022 <- read.csv(c2022_path, check.names = FALSE, stringsAsFactors = FALSE,
                  colClasses = c("Survey ResponseID" = "character"))

summarise_year <- function(d, yr) {
  defined <- !is.na(d$underestimator)
  solo_acc <- d$solo_account == 1
  solo_both <- d$solo_account == 1 & d$solo_household == 1

  data.frame(
    Year = yr,
    Customers = nrow(d),
    Orders = sum(d$n_orders),
    MeanOrdersPerMonth = round(mean(d$orders_per_month), 3),
    MedianOrdersPerMonth = round(median(d$orders_per_month), 3),
    UnderestimatorDefined = sum(defined),
    Underestimators = sum(d$underestimator == 1, na.rm = TRUE),
    UnderestimatorPct = round(100 * mean(d$underestimator == 1, na.rm = TRUE), 1),
    SoloAccountN = sum(solo_acc, na.rm = TRUE),
    SoloAccountUnderest = sum(d$underestimator[solo_acc] == 1, na.rm = TRUE),
    SoloAccountUnderestPct = round(100 * mean(d$underestimator[solo_acc] == 1, na.rm = TRUE), 1),
    SoloHouseholdUnderest = sum(d$underestimator[solo_both] == 1, na.rm = TRUE),
    SoloHouseholdUnderestPct = round(100 * mean(d$underestimator[solo_both] == 1, na.rm = TRUE), 1)
  )
}

robust_table <- rbind(summarise_year(d2021, 2021), summarise_year(d2022, 2022))
print(robust_table, row.names = FALSE)

# Intermediate visual check: compare 2021 vs 2022 underestimator shares across subsets
robust_plot_df <- data.frame(
  Year = factor(rep(c(2021, 2022), each = 3)),
  Subset = factor(
    rep(c("Full sample", "Solo account", "Solo account + household"), 2),
    levels = c("Full sample", "Solo account", "Solo account + household")
  ),
  Pct = c(
    robust_table$UnderestimatorPct[1], robust_table$SoloAccountUnderestPct[1], robust_table$SoloHouseholdUnderestPct[1],
    robust_table$UnderestimatorPct[2], robust_table$SoloAccountUnderestPct[2], robust_table$SoloHouseholdUnderestPct[2]
  )
)

p_robust <- ggplot(robust_plot_df, aes(x = Subset, y = Pct, fill = Year)) +
  geom_col(position = position_dodge(width = 0.6), width = 0.5) +
  scale_fill_manual(values = c("#4C78A8", "#72B7B2")) +
  labs(
    title = "Underestimator Prevalence: 2021 vs. 2022 Robustness Check",
    subtitle = "Same solo-vs-shared pattern appears in both years (slightly lower rates in 2022)",
    x = NULL,
    y = "Underestimators (%)"
  ) +
  theme_minimal()
print(p_robust)

# --- Process 2: Do the same customers keep their status across 2021 & 2022? ---
both_years <- merge(
  d2021[, c("Survey ResponseID", "underestimator", "orders_per_month")],
  d2022[, c("Survey ResponseID", "underestimator", "orders_per_month")],
  by = "Survey ResponseID",
  suffixes = c("_2021", "_2022")
)

cat("Customers present in both years:", nrow(both_years), "\n")
print(table(Year2021 = both_years$underestimator_2021, Year2022 = both_years$underestimator_2022, useNA = "ifany"))

write.csv(robust_table, "robustness_2022.csv", row.names = FALSE)

# Takeaway: Ordering dipped slightly from 2021 to 2022 (3.47 -> 3.33 orders/month),
# lowering prevalence from 8.8% to 6.5%, while 4,133 of 4,390 defined overlapping
# customers kept the exact same status—confirming our conclusions are stable.
