#!/usr/bin/env Rscript
# Stage 01: build the analysis base dataset for one calendar year.
#
# The proposal restricts each customer to a single year of transactions (2021,
# post-COVID buying behaviour), because the full table is too large. This script
# filters the item-level purchases to that year and attaches the customer's
# survey answers. Rows stay item-level here; grouping items into orders and
# building `underestimator` and the analysis subsets happen in the next stage.
#
# The year is a parameter so the same code can produce the 2022 robustness table.
#
# Usage:
#   Rscript 01_build_dataset.R [year] [purchases.csv] [survey.csv] [output.csv]
#
# Defaults: year 2021, amazon-purchases.csv, survey.csv, amazon_<year>.csv

suppressPackageStartupMessages(library(data.table))

args <- commandArgs(trailingOnly = TRUE)
year           <- if (length(args) >= 1) as.integer(args[1]) else 2021L
purchases_path <- if (length(args) >= 2) args[2] else "amazon-purchases.csv"
survey_path    <- if (length(args) >= 3) args[3] else "survey.csv"
output_path    <- if (length(args) >= 4) args[4] else sprintf("amazon_%d.csv", year)
KEY <- "Survey ResponseID"

if (is.na(year)) stop("year must be a 4-digit calendar year, e.g. 2021")

# Read everything as character so values are preserved exactly (product titles
# contain quotes and commas). read.csv handles standard CSV escaping; fread in
# this environment does not (see CONTRIBUTING.md).
read_raw <- function(path) {
  as.data.table(read.csv(path, check.names = FALSE, colClasses = "character",
                         na.strings = character(0), comment.char = "",
                         encoding = "UTF-8"))
}

purchases <- read_raw(purchases_path)
survey    <- read_raw(survey_path)

if (!KEY %in% names(purchases)) stop("Purchases file is missing the key column")
if (!KEY %in% names(survey))    stop("Survey file is missing the key column")
if (!"Order Date" %in% names(purchases)) stop("Purchases file is missing 'Order Date'")

n_input <- nrow(purchases)
dates <- as.Date(purchases[["Order Date"]], format = "%Y-%m-%d")
if (anyNA(dates)) {
  stop(sprintf("%d purchase rows have an unparseable Order Date", sum(is.na(dates))))
}

purchases <- purchases[format(dates, "%Y") == as.character(year)]
if (nrow(purchases) == 0L) stop(sprintf("No purchases found in %d", year))

if (anyDuplicated(survey[[KEY]])) {
  warning("duplicate survey ids found; keeping the first row per customer")
  survey <- unique(survey, by = KEY)
}

# Left join that keeps the filtered purchases' row order.
merged <- survey[purchases, on = KEY]
survey_cols <- setdiff(names(survey), KEY)
setcolorder(merged, c(names(purchases), survey_cols))

n_missing_survey <- sum(!merged[[KEY]] %in% survey[[KEY]])

cat(sprintf("year                   : %d\n", year))
cat(sprintf("purchase rows in       : %s\n", format(n_input, big.mark = ",")))
cat(sprintf("purchase rows kept     : %s\n", format(nrow(merged), big.mark = ",")))
cat(sprintf("customers with orders  : %s\n", format(uniqueN(merged[[KEY]]), big.mark = ",")))
cat(sprintf("survey customers       : %s\n", format(nrow(survey), big.mark = ",")))
cat(sprintf("rows without survey    : %s\n", format(n_missing_survey, big.mark = ",")))
cat(sprintf("date range             : %s to %s\n", min(dates[format(dates, "%Y") == as.character(year)]),
    max(dates[format(dates, "%Y") == as.character(year)])))
cat(sprintf("output                 : %s (%d columns)\n", output_path, ncol(merged)))

fwrite(merged, output_path)
