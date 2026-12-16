#!/usr/bin/env Rscript
# Shared data preparation (used by both Part I and Part II).
# Merge the Amazon purchases and survey datasets on customer id.
#
# Key: purchases "Survey ResponseID" == survey "Survey ResponseID".
# Purchases are one row per item (many per customer); the survey is one row per
# customer, so we left-join survey answers onto every purchase row.
#
# Reads with base read.csv (which unescapes standard CSV quoting correctly),
# joins with base R `match` (necessary lookup helper outside the course labs)
# and writes with write.csv/sprintf. No data.table: `fread` corrupts quoted
# product titles in the tested version (1.18.6.1), and data.table is outside
# the course scope (docs/decisions.md D004, D016).
#
# Usage:
#   Rscript merge_datasets.R [purchases.csv] [survey.csv] [output.csv]

args <- commandArgs(trailingOnly = TRUE)
purchases_path <- if (length(args) >= 1) args[1] else "amazon-purchases.csv"
survey_path    <- if (length(args) >= 2) args[2] else "survey.csv"
output_path    <- if (length(args) >= 3) args[3] else "amazon_merged.csv"
KEY <- "Survey ResponseID"

read_raw <- function(path) {
  # Read everything as character so nothing is silently coerced, and keep
  # empty fields as "" (na.strings = character(0)) to match the Python output.
  read.csv(path, check.names = FALSE, colClasses = "character",
           na.strings = character(0), comment.char = "", encoding = "UTF-8")
}

purchases <- read_raw(purchases_path)
survey    <- read_raw(survey_path)

if (!KEY %in% names(purchases)) stop("Purchases file is missing the key column")
if (!KEY %in% names(survey))    stop("Survey file is missing the key column")

if (length(unique(survey[[KEY]])) < length(survey[[KEY]])) {
  warning("duplicate survey ids found; keeping the first row per customer")
  survey <- survey[match(unique(survey[[KEY]]), survey[[KEY]]), , drop = FALSE]
}

# Left join keeping the purchases' row order: look up each purchase's survey
# row by customer id and append the survey answer columns.
n_purchase_customers <- length(unique(purchases[[KEY]]))
n_survey_rows <- nrow(survey)
survey_cols <- setdiff(names(survey), KEY)
idx <- match(purchases[[KEY]], survey[[KEY]])
merged <- purchases
for (col in survey_cols) {
  merged[[col]] <- survey[[col]][idx]
}

unmatched_ids  <- unique(merged[[KEY]][is.na(idx)])
unmatched_rows <- sum(is.na(idx))
cat(sprintf("purchase rows written  : %s\n", format(nrow(merged), big.mark = ",")))
cat(sprintf("survey rows available  : %s\n", format(n_survey_rows,  big.mark = ",")))
cat(sprintf("customers matched      : %s\n", format(n_purchase_customers, big.mark = ",")))
cat(sprintf("unmatched customers    : %s\n", format(length(unmatched_ids), big.mark = ",")))
cat(sprintf("unmatched purchase rows: %s\n", format(unmatched_rows, big.mark = ",")))
cat(sprintf("output                 : %s (%d survey columns added)\n",
            output_path, length(survey_cols)))

write.csv(merged, output_path, row.names = FALSE)
