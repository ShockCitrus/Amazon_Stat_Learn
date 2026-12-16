#!/usr/bin/env Rscript
# Part I (proposal, confirmatory) — Stage 01: build the analysis base datasets
# for one calendar year.
#
# The proposal restricts each customer to a single year of transactions (2021,
# post-COVID buying behaviour), because the full table is too large. This script
# filters the item-level purchases to that year, attaches the customer's survey
# answers, and builds the customer-level table with the actual order frequency,
# the binary `underestimator` variable and the analysis subset flags.
#
# `underestimator` (decided with Diego, see docs/decisions.md D011):
#   - an order is one distinct Order Date for a customer;
#   - orders_per_month = distinct orders / 12;
#   - self-reported `Q-amazon-use-how-oft` gives the upper bound of the range
#     ("Less than 5" -> 5, "5 - 10" -> 10); the open "More than 10" group is
#     excluded (underestimator = NA) because it cannot underestimate;
#   - underestimator = 1 when orders_per_month > upper bound, else 0.
#
# Subsets (proposal): full sample, solo account (`Q-amazon-use-howmany` == 1)
# and solo account + solo household (`Q-amazon-use-hh-size` == 1).
#
# The year is a parameter so the same code can produce the 2022 robustness table.
#
# Usage:
#   Rscript 01_build_dataset.R [year] [purchases.csv] [survey.csv] [output.csv] [customers.csv]
#
# Defaults: year 2021, amazon-purchases.csv, survey.csv, amazon_<year>.csv,
#           customers_<year>.csv
#
# R scope note: base R + dplyr verbs seen in the course labs (group_by,
# summarise, %>%). `match`, `as.Date`/`format`, `grepl`, `write.csv` and
# `sprintf` are necessary lookup, date, multi-select, I/O and progress helpers
# outside the lab code (docs/decisions.md D012, D016). No data.table.

suppressPackageStartupMessages(library(dplyr))

args <- commandArgs(trailingOnly = TRUE)
year           <- if (length(args) >= 1) as.integer(args[1]) else 2021L
purchases_path <- if (length(args) >= 2) args[2] else "amazon-purchases.csv"
survey_path    <- if (length(args) >= 3) args[3] else "survey.csv"
output_path    <- if (length(args) >= 4) args[4] else sprintf("amazon_%d.csv", year)
customers_path <- if (length(args) >= 5) args[5] else sprintf("customers_%d.csv", year)
KEY <- "Survey ResponseID"

if (is.na(year)) stop("year must be a 4-digit calendar year, e.g. 2021")

# Read everything as character so values are preserved exactly (product titles
# contain quotes and commas). Base read.csv handles standard CSV escaping.
read_raw <- function(path) {
  read.csv(path, check.names = FALSE, colClasses = "character",
           na.strings = character(0), comment.char = "", encoding = "UTF-8")
}

purchases <- read_raw(purchases_path)
survey    <- read_raw(survey_path)

if (!KEY %in% names(purchases)) stop("Purchases file is missing the key column")
if (!KEY %in% names(survey))    stop("Survey file is missing the key column")
if (!"Order Date" %in% names(purchases)) stop("Purchases file is missing 'Order Date'")

n_input <- nrow(purchases)
dates <- as.Date(purchases[["Order Date"]], format = "%Y-%m-%d")
if (any(is.na(dates))) {
  stop(sprintf("%d purchase rows have an unparseable Order Date", sum(is.na(dates))))
}

year_rows <- format(dates, "%Y") == as.character(year)
purchases <- purchases[year_rows, , drop = FALSE]
dates_year <- dates[year_rows]
if (nrow(purchases) == 0L) stop(sprintf("No purchases found in %d", year))

if (length(unique(survey[[KEY]])) < length(survey[[KEY]])) {
  warning("duplicate survey ids found; keeping the first row per customer")
  survey <- survey[match(unique(survey[[KEY]]), survey[[KEY]]), , drop = FALSE]
}

# Left join keeping the filtered purchases' row order: attach the matching
# survey row to every purchase row (base `match` lookup).
survey_cols <- setdiff(names(survey), KEY)
purchase_customer_id <- purchases[[KEY]]
idx <- match(purchase_customer_id, survey[[KEY]])
merged <- purchases
for (col in survey_cols) {
  merged[[col]] <- survey[[col]][idx]
}

n_missing_survey <- sum(is.na(idx))

# ---------------------------------------------------------------------------
# Customer-level aggregation: one row per customer.
# An order is one distinct Order Date for the customer (proposal): item rows
# are grouped by customer and Order Date before counting orders.
# ---------------------------------------------------------------------------
items_dat <- data.frame(
  customer_id = merged[[KEY]],
  category    = merged[["Category"]],
  order_date  = merged[["Order Date"]]
)
items <- items_dat %>%
  group_by(customer_id) %>%
  summarise(
    n_items      = length(customer_id),
    n_categories = length(unique(category[category != ""])),
    n_orders     = length(unique(order_date))
  ) %>%
  as.data.frame()
items <- items[match(unique(merged[[KEY]]), items$customer_id), , drop = FALSE]

item_idx <- match(items$customer_id, survey[[KEY]])
customers <- cbind(survey[item_idx, , drop = FALSE],
                   items[, c("n_items", "n_categories", "n_orders"), drop = FALSE])
customers <- customers[, c(KEY, setdiff(names(customers), KEY)), drop = FALSE]

customers$orders_per_month <- customers$n_orders / 12

# Self-reported frequency: upper bound of the reported range.
reported_often <- customers[["Q-amazon-use-how-oft"]]
upper_map <- c("Less than 5 times per month" = 5,
               "5 - 10 times per month"      = 10,
               "More than 10 times per month" = NA_real_)
if (!all(reported_often %in% names(upper_map))) {
  stop("Unexpected answer(s) in Q-amazon-use-how-oft")
}
customers$reported_often <- reported_often
customers$reported_upper <- as.numeric(upper_map[reported_often])
customers$underestimator <- ifelse(is.na(customers$reported_upper), NA_integer_,
                                   as.integer(customers$orders_per_month >
                                              customers$reported_upper))

# Analysis subsets (proposal): solo account and solo account + solo household.
customers$solo_account <- as.integer(customers[["Q-amazon-use-howmany"]] == "1 (just me!)")
customers$solo_household <- as.integer(customers[["Q-amazon-use-hh-size"]] == "1 (just me!)")

# 2021 life changes (comma-separated multi-select) -> binary indicators.
life_changes <- customers[["Q-life-changes"]]
customers$lost_job <- as.integer(grepl("Lost a job", life_changes))
customers$divorce <- as.integer(grepl("Divorce", life_changes))
customers$moved <- as.integer(grepl("Moved place of residence", life_changes))
customers$had_child <- as.integer(grepl("Had a child", life_changes))
customers$pregnant <- as.integer(grepl("Became pregnant", life_changes))
# Negative shocks (job loss, divorce) vs logistical changes (move, child,
# pregnancy) as proposed.
customers$negative_shock <- as.integer(customers$lost_job == 1L | customers$divorce == 1L)
customers$logistical_shock <- as.integer(customers$moved == 1L |
                                           customers$had_child == 1L |
                                           customers$pregnant == 1L)

# Current substance use indicators (survey answers: Yes / No / stopped / NA).
customers$current_smoker <- as.integer(customers[["Q-substance-use-cigarettes"]] == "Yes")
customers$current_marijuana <- as.integer(customers[["Q-substance-use-marijuana"]] == "Yes")
customers$current_alcohol <- as.integer(customers[["Q-substance-use-alcohol"]] == "Yes")

cat(sprintf("year                   : %d\n", year))
cat(sprintf("purchase rows in       : %s\n", format(n_input, big.mark = ",")))
cat(sprintf("purchase rows kept     : %s\n", format(nrow(merged), big.mark = ",")))
cat(sprintf("customers with orders  : %s\n", format(length(unique(merged[[KEY]])), big.mark = ",")))
cat(sprintf("survey customers       : %s\n", format(nrow(survey), big.mark = ",")))
cat(sprintf("rows without survey    : %s\n", format(n_missing_survey, big.mark = ",")))
cat(sprintf("date range             : %s to %s\n", min(dates_year), max(dates_year)))
cat(sprintf("orders (customer-date) : %s\n", format(sum(customers$n_orders), big.mark = ",")))
cat(sprintf("underestimators        : %s of %s defined (%.1f%%), %d excluded (>10)\n",
    format(sum(customers$underestimator == 1L, na.rm = TRUE), big.mark = ","),
    format(sum(!is.na(customers$underestimator)), big.mark = ","),
    100 * mean(customers$underestimator == 1L, na.rm = TRUE),
    sum(is.na(customers$underestimator))))
cat(sprintf("solo account           : %s\n", format(sum(customers$solo_account == 1L), big.mark = ",")))
cat(sprintf("solo account + hh      : %s\n", format(sum(customers$solo_account == 1L & customers$solo_household == 1L), big.mark = ",")))
cat(sprintf("output item-level      : %s (%d columns)\n", output_path, ncol(merged)))
cat(sprintf("output customer-level  : %s (%d columns)\n", customers_path, ncol(customers)))

write.csv(merged, output_path, row.names = FALSE)
write.csv(customers, customers_path, row.names = FALSE)
