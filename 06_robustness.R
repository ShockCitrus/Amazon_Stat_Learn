#!/usr/bin/env Rscript
# Part I (proposal, confirmatory) — Stage 06: 2022 robustness check of order
# rates and underestimator prevalence.
#
# The proposal asks to check 2022 order rates "just in case habits changed in
# between". The survey has no timestamp (docs/decisions.md D007), so we cannot
# check when respondents answered relative to 2021; here we compare the 2021
# and 2022 customer-level order rates from stage 01 and how the same survey
# answers classify customers in each year. Full models are not re-run on 2022
# (agreed with Diego); this is an order-rate robustness check only.
#
# Usage:
#   Rscript 06_robustness.R [customers_2021.csv] [customers_2022.csv]
#
# R scope note: base R constructs from the course labs; `match`/`write.csv`/
# `sprintf` are necessary lookup/I/O helpers outside lab code.

args <- commandArgs(trailingOnly = TRUE)
c2021_path <- if (length(args) >= 1) args[1] else "customers_2021.csv"
c2022_path <- if (length(args) >= 2) args[2] else "customers_2022.csv"

for (p in c(c2021_path, c2022_path)) {
  if (!file.exists(p)) stop(paste(p, "was not found; run 01_build_dataset.R for both years"))
}

d2021 <- read.csv(c2021_path, check.names = FALSE, stringsAsFactors = FALSE,
                  colClasses = c("Survey ResponseID" = "character"))
d2022 <- read.csv(c2022_path, check.names = FALSE, stringsAsFactors = FALSE,
                  colClasses = c("Survey ResponseID" = "character"))

summarise_year <- function(d, year) {
  defined <- !is.na(d$underestimator)
  data.frame(
    Year = year,
    Customers = nrow(d),
    Orders = sum(d$n_orders),
    MeanOrdersPerMonth = mean(d$orders_per_month),
    MedianOrdersPerMonth = median(d$orders_per_month),
    UnderestimatorDefined = sum(defined),
    Underestimators = sum(d$underestimator == 1L, na.rm = TRUE),
    UnderestimatorPct = round(100 * mean(d$underestimator == 1L, na.rm = TRUE), 1),
    SoloAccountN = sum(d$solo_account == 1L),
    SoloAccountUnderest = sum(d$underestimator[d$solo_account == 1L] == 1L, na.rm = TRUE),
    SoloAccountUnderestPct = round(100 * mean(d$underestimator[d$solo_account == 1L] == 1L,
                                              na.rm = TRUE), 1),
    SoloHouseholdUnderest = sum(d$underestimator[d$solo_account == 1L &
                                                   d$solo_household == 1L] == 1L, na.rm = TRUE),
    SoloHouseholdUnderestPct = round(100 * mean(d$underestimator[d$solo_account == 1L &
                                                                   d$solo_household == 1L] == 1L,
                                                na.rm = TRUE), 1)
  )
}

robust_table <- rbind(summarise_year(d2021, 2021L), summarise_year(d2022, 2022L))
cat("Order rates and underestimator prevalence by year:\n")
print(robust_table, row.names = FALSE)

# Same customers in both years: cross-tab of underestimator status.
common_ids <- unique(d2021[["Survey ResponseID"]][
  d2021[["Survey ResponseID"]] %in% d2022[["Survey ResponseID"]]])
d2021_common <- d2021[match(common_ids, d2021[["Survey ResponseID"]]), ]
d2022_common <- d2022[match(common_ids, d2022[["Survey ResponseID"]]), ]
cat(sprintf("\nCustomers present in both years: %d\n", length(common_ids)))
cat("Underestimator in 2021 vs 2022 (same customers):\n")
print(table(`2021` = d2021_common$underestimator,
            `2022` = d2022_common$underestimator, useNA = "ifany"))

cat("\nSelf-reported frequency distribution (2021 sample vs 2022 sample):\n")
print(table(`2021` = d2021[["Q-amazon-use-how-oft"]]))
print(table(`2022` = d2022[["Q-amazon-use-how-oft"]]))

write.csv(robust_table, "robustness_2022.csv", row.names = FALSE)
cat("\noutput robustness    : robustness_2022.csv\n")
