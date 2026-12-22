#!/usr/bin/env Rscript
# Merge the Amazon purchases and survey datasets on customer id.
#
# Key: purchases "Survey ResponseID" == survey "Survey ResponseID".
# Purchases are one row per item (many per customer); the survey is one row per
# customer, so we left-join survey answers onto every purchase row.
#
# Legacy helper: merge_datasets.py (the earlier Python version of this join).
# Reads with utils::read.csv (base R), which unescapes standard CSV quoting
# correctly; joins and writes with data.table.
#
# Note: data.table::fread in this environment does not unescape doubled quotes
# inside quoted fields (e.g. `8"" HD` stays as two quote characters), which
# corrupts product titles, so fread is deliberately not used for reading here.
#
# Usage:
#   Rscript merge_datasets.R [purchases.csv] [survey.csv] [output.csv]

suppressPackageStartupMessages(library(data.table))

args <- commandArgs(trailingOnly = TRUE)
purchases_path <- if (length(args) >= 1) args[1] else "amazon-purchases.csv"
survey_path    <- if (length(args) >= 2) args[2] else "survey.csv"
output_path    <- if (length(args) >= 3) args[3] else "amazon_merged.csv"
KEY <- "Survey ResponseID"

if (!file.exists(purchases_path)) stop("Purchases file not found: ", purchases_path)
if (!file.exists(survey_path))    stop("Survey file not found: ", survey_path)

read_raw <- function(path) {
  # Read everything as character so nothing is silently coerced, and keep
  # empty fields as "" (na.strings = character(0)) to match the Python output.
  as.data.table(read.csv(path, check.names = FALSE, colClasses = "character",
                         na.strings = character(0), comment.char = "",
                         encoding = "UTF-8"))
}

purchases <- read_raw(purchases_path)
survey    <- read_raw(survey_path)

if (!KEY %in% names(purchases)) stop("Purchases file is missing the key column")
if (!KEY %in% names(survey))    stop("Survey file is missing the key column")

if (anyDuplicated(survey[[KEY]])) {
  warning("duplicate survey ids found; keeping the first row per customer")
  survey <- unique(survey, by = KEY)
}

# x[y] is a left join that keeps y's (purchases) row order.
merged <- survey[purchases, on = KEY]

# Put purchase columns first, then the survey answers (same as Python output).
survey_cols <- setdiff(names(survey), KEY)
setcolorder(merged, c(names(purchases), survey_cols))

matched_ids    <- unique(purchases[[KEY]][purchases[[KEY]] %in% survey[[KEY]]])
unmatched_ids  <- unique(purchases[[KEY]][!purchases[[KEY]] %in% survey[[KEY]]])
unmatched_rows <- sum(!purchases[[KEY]] %in% survey[[KEY]])
cat(sprintf("purchase rows written  : %s\n", format(nrow(merged), big.mark = ",")))
cat(sprintf("survey rows available  : %s\n", format(nrow(survey),  big.mark = ",")))
cat(sprintf("customers matched      : %s\n", format(length(matched_ids), big.mark = ",")))
cat(sprintf("unmatched customers    : %s\n", format(length(unmatched_ids), big.mark = ",")))
cat(sprintf("unmatched purchase rows: %s\n", format(unmatched_rows, big.mark = ",")))
cat(sprintf("output                 : %s (%d survey columns added)\n", output_path, length(survey_cols)))

fwrite(merged, output_path)
