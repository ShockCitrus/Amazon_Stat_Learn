#!/usr/bin/env Rscript
# Standalone full-history merge of the item-level purchases with the survey on
# "Survey ResponseID" (left join: every purchase row keeps its customer answers).
#
# Usage: Rscript merge_datasets.R [purchases.csv] [survey.csv] [output.csv]
# Runs on its own; the numbered stages read the raw CSVs directly.
#
# Scope note: outside the labs we need `commandArgs`/`sprintf` (CLI), `match`
# (join), `normalizePath` (output guard) and `write.csv`.

args <- commandArgs(trailingOnly = TRUE)
purchases_path <- if (length(args) >= 1) args[1] else "amazon-purchases.csv"
survey_path    <- if (length(args) >= 2) args[2] else "survey.csv"
output_path    <- if (length(args) >= 3) args[3] else "amazon_merged.csv"
KEY <- "Survey ResponseID"

# Refuse to write an output over an input file.
check_output_path <- function(output_path, input_paths) {
  out <- normalizePath(output_path, mustWork = FALSE)
  for (in_path in input_paths) {
    if (out == normalizePath(in_path, mustWork = FALSE)) {
      stop(sprintf("Output path '%s' is also an input file; refusing to overwrite it",
                   output_path))
    }
  }
}
check_output_path(output_path, c(purchases_path, survey_path))

read_raw <- function(path) {
  # All character, empty fields kept as "" (no silent coercion).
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

# Left join by id, keeping purchase row order; append in place to spare memory.
n_survey_rows <- nrow(survey)
survey_cols <- setdiff(names(survey), KEY)
purchase_ids <- purchases[[KEY]]
idx <- match(purchase_ids, survey[[KEY]])
for (col in survey_cols) {
  purchases[[col]] <- survey[[col]][idx]
}
merged <- purchases
rm(purchases)

unmatched_ids  <- unique(purchase_ids[is.na(idx)])
unmatched_rows <- sum(is.na(idx))
matched_customers <- length(unique(purchase_ids[!is.na(idx)]))
# ---- Output ----
cat(sprintf("purchase rows written  : %s\n", format(nrow(merged), big.mark = ",")))
cat(sprintf("survey rows available  : %s\n", format(n_survey_rows,  big.mark = ",")))
cat(sprintf("customers matched      : %s\n", format(matched_customers, big.mark = ",")))
cat(sprintf("unmatched customers    : %s\n", format(length(unmatched_ids), big.mark = ",")))
cat(sprintf("unmatched purchase rows: %s\n", format(unmatched_rows, big.mark = ",")))
cat(sprintf("output                 : %s (%d survey columns added)\n",
            output_path, length(survey_cols)))

write.csv(merged, output_path, row.names = FALSE, na = "")
