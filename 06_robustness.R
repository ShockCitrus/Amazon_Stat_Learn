# ==============================================================================
# Question 6 (descriptive check): Since the survey has no timestamp, do the 2021
# order rates and underestimator prevalence look similar when we look at 2022?
#
# This is a descriptive order-rate / prevalence check, NOT a validation of the
# 01-05 models. The survey self-report has no date, so the same fixed self-report
# is applied to 2022 orders, and the classification (`04`) and regression (`05`)
# models are not refitted for 2022. We only compare monthly order rates,
# underestimator shares, and year-to-year status stability for customers active
# in both years.
# ==============================================================================

library(ggplot2)

if (!exists("year") || !is.numeric(year) || length(year) != 1 || is.na(year)) year <- 2021
year <- as.integer(year)

# --- Process 1: How do 2021 and 2022 order rates and shares compare? ----------
# Grab the 2021 customer table (running 01 if not in memory yet). The 2021 table
# must exist, be non-empty, and carry a matching (non-NULL) year attribute.
base_2021_ok <- function() {
  exists("year") && is.numeric(year) && length(year) == 1 && !is.na(year) &&
    as.integer(year) == 2021L &&
    exists("customers") && is.data.frame(customers) && nrow(customers) > 0 &&
    !is.null(attr(customers, "year")) &&
    length(attr(customers, "year")) == 1 &&
    !is.na(attr(customers, "year")) &&
    as.integer(attr(customers, "year")) == 2021L
}

if (!base_2021_ok()) {
  year <- 2021L
  source("01_build_dataset.R")
}
if (!base_2021_ok()) {
  stop("Could not load the 2021 customer table; run 01_build_dataset.R 2021 manually and check its output.",
       call. = FALSE)
}
d2021 <- customers

# Build 2022 in an isolated environment so the global workspace is not polluted:
# 01's assignments land in `env_2022`, while `purchases_raw` / `survey` may still be
# reused from the global workspace through the parent environment (fine, and it
# avoids re-reading the CSVs). Note that 01 still writes `amazon_2022.csv` /
# `customers_2022.csv` as an intentional side effect; the 2021 workspace state
# (`customers`, `merged`, `year`) is preserved.
env_2022 <- new.env(parent = globalenv())
env_2022$year <- 2022L
d2022 <- NULL
robustness_error <- NULL

# Only assign `d2022` when the build AND the sanity checks both pass; on any
# failure the handler leaves `d2022` as NULL so a stale or wrong-year table can
# never leak into the comparison below.
d2022 <- tryCatch(
  local({
    source("01_build_dataset.R", local = env_2022)
    cand <- env_2022$customers
    if (!is.data.frame(cand) || nrow(cand) == 0) stop("2022 build returned no customers")
    # Guard against a stray year argument (e.g. a CLI year) overriding the build
    built_year <- attr(cand, "year")
    if (!is.null(built_year) && as.integer(built_year) != 2022L) {
      stop("2022 build returned data for year ", as.integer(built_year),
           " instead of 2022; check the year handling in 01_build_dataset.R")
    }
    cand
  }),
  error = function(e) {
    robustness_error <<- conditionMessage(e)
    message("2022 robustness check could not be completed: ", robustness_error)
    NULL
  }
)

# Always restore the workspace year, whether or not the 2022 run succeeded
year <- 2021L

if (is.null(d2022)) {
  stop("2022 robustness check failed: ", robustness_error, call. = FALSE)
}

# NA-safe helpers: a percentage is NA (not NaN) when the denominator is empty
pct_under <- function(flag, keep) {
  x <- flag[keep]
  x <- x[!is.na(x)]
  if (length(x) == 0) return(NA_real_)
  round(100 * mean(x == 1), 1)
}

n_under <- function(flag, keep) sum(flag[keep] == 1, na.rm = TRUE)

mean_or_na <- function(x, f) {
  x <- x[!is.na(x)]
  if (length(x) == 0) return(NA_real_)
  round(f(x), 3)
}

summarise_year <- function(d, yr) {
  n <- nrow(d)
  under <- if (n > 0) as.numeric(d$underestimator) else numeric(0)
  all_rows <- rep(TRUE, n)
  defined <- !is.na(under)
  solo_acc <- !is.na(d$solo_account) & d$solo_account == 1
  solo_both <- solo_acc & !is.na(d$solo_household) & d$solo_household == 1

  data.frame(
    Year = yr,
    Customers = n,
    Orders = if (n > 0) sum(d$n_orders, na.rm = TRUE) else NA_real_,
    MeanOrdersPerMonth = mean_or_na(d$orders_per_month, mean),
    MedianOrdersPerMonth = mean_or_na(d$orders_per_month, median),
    UnderestimatorDefined = sum(defined),
    Underestimators = n_under(under, all_rows),
    UnderestimatorPct = pct_under(under, all_rows),
    SoloAccountN = sum(solo_acc),
    SoloAccountDefined = sum(solo_acc & defined),
    SoloAccountUnderest = n_under(under, solo_acc),
    SoloAccountUnderestPct = pct_under(under, solo_acc),
    SoloHouseholdN = sum(solo_both),
    SoloHouseholdDefined = sum(solo_both & defined),
    SoloHouseholdUnderest = n_under(under, solo_both),
    SoloHouseholdUnderestPct = pct_under(under, solo_both)
  )
}

cat("Descriptive 2022 order-rate / prevalence check (not a model validation).\n")
cat("The survey has no timestamp, so the same fixed self-report is applied to 2022; the 04/05 models are not refitted for 2022.\n\n")
robust_table <- rbind(summarise_year(d2021, 2021), summarise_year(d2022, 2022))
print(robust_table, row.names = FALSE)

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

if (all(is.na(robust_plot_df$Pct))) {
  message("Prevalence plot skipped: no underestimator percentages available for either year.")
} else {
  p_robust <- ggplot(robust_plot_df, aes(x = Subset, y = Pct, fill = Year)) +
    geom_col(position = position_dodge(width = 0.6), width = 0.5) +
    scale_fill_manual(values = c("#4C78A8", "#72B7B2")) +
    labs(
      title = "Underestimator Prevalence: 2021 vs. 2022 Order-Rate Check",
      subtitle = "Descriptive prevalence using the same fixed survey self-report (no survey timestamp)",
      x = NULL,
      y = "Underestimators (%)"
    ) +
    theme_minimal()
  print(p_robust)
}

# --- Process 2: Do the same customers keep their status across 2021 & 2022? ---
both_years <- merge(
  d2021[, c("Survey ResponseID", "underestimator")],
  d2022[, c("Survey ResponseID", "underestimator")],
  by = "Survey ResponseID",
  suffixes = c("_2021", "_2022")
)

cat("Customers present in both years:", nrow(both_years), "\n")
trans_tab <- table(
  Year2021 = both_years$underestimator_2021,
  Year2022 = both_years$underestimator_2022,
  useNA = "ifany"
)
print(trans_tab)

both_def <- !is.na(both_years$underestimator_2021) & !is.na(both_years$underestimator_2022)
n_both_def <- sum(both_def)

if (n_both_def > 0) {
  same_status <- sum(both_years$underestimator_2021[both_def] == both_years$underestimator_2022[both_def])
  cat(sprintf("Defined in both years: %d | Same status: %d (%.1f%%)\n",
              n_both_def, same_status, 100 * same_status / n_both_def))

  # Simple base-R Cohen's kappa for the 2x2 table of defined statuses
  def_tab <- table(
    factor(both_years$underestimator_2021[both_def], levels = c(0, 1)),
    factor(both_years$underestimator_2022[both_def], levels = c(0, 1))
  )
  po <- sum(diag(def_tab)) / n_both_def
  pe <- sum(rowSums(def_tab) * colSums(def_tab)) / n_both_def^2
  kappa <- if (is.na(pe) || pe >= 1) NA_real_ else (po - pe) / (1 - pe)
  cat(sprintf("Agreement beyond chance (Cohen's kappa, defined 2x2 table): %s\n",
              ifelse(is.na(kappa), "NA (no variation to compare)", round(kappa, 3))))

  # Persistence among 2021 underestimators is the more informative number: the
  # same-status share above is dominated by the much larger non-underestimator group.
  u2021 <- both_years$underestimator_2021[both_def] == 1
  n_u2021 <- sum(u2021)
  n_u2021_stay <- sum(u2021 & both_years$underestimator_2022[both_def] == 1)
  if (n_u2021 > 0) {
    cat(sprintf("Persistence among 2021 underestimators: %d/%d (%.1f%%) still underestimators in 2022\n",
                n_u2021_stay, n_u2021, 100 * n_u2021_stay / n_u2021))
    cat(sprintf("Note: the %.1f%% same-status figure mostly reflects the %d of %d defined customers who are non-underestimators in 2021, so it should not be read as persistence of underestimation.\n",
                100 * same_status / n_both_def, n_both_def - n_u2021, n_both_def))
  } else {
    cat("Persistence among 2021 underestimators: skipped (no 2021 underestimators defined in both years)\n")
  }
} else {
  cat("Defined in both years: 0 | same-status percentage and kappa skipped (no customers defined in both years)\n")
}

write.csv(robust_table, "robustness_2022.csv", row.names = FALSE)

# Keep the transition table too, so the stability check is reproducible from output.
# With no overlapping customers the table is 0 x 0 and as.data.frame() has no
# Freq column, so build the empty schema explicitly in that case.
if (nrow(both_years) == 0) {
  trans_df <- data.frame(Year2021 = character(0), Year2022 = character(0),
                         Count = integer(0), stringsAsFactors = FALSE)
} else {
  trans_df <- as.data.frame(trans_tab, stringsAsFactors = FALSE)
  names(trans_df) <- c("Year2021", "Year2022", "Count")
  trans_df$Year2021 <- ifelse(is.na(trans_df$Year2021), "Undefined (NA)", as.character(trans_df$Year2021))
  trans_df$Year2022 <- ifelse(is.na(trans_df$Year2022), "Undefined (NA)", as.character(trans_df$Year2022))
}
write.csv(trans_df, "robustness_transitions_2022.csv", row.names = FALSE)

# Interpretation: this is a descriptive 2022 order-rate / prevalence check. The
# survey has no timestamp, so the same self-report bracket is applied to 2022
# orders; the 2022 shares are not an independent measurement of self-report, and
# the 01-05 models were not refitted for 2022. Any difference between years mixes
# real behaviour change with measurement timing, so treat it as context rather
# than as validation of the earlier results.
