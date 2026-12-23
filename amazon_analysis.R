#!/usr/bin/env Rscript
# ==============================================================================
# Amazon Statistical Learning — single-file analysis pipeline
#
# This script combines the six numbered pipeline stages (01-06) into one file,
# keeping the same analysis logic, outputs and printed diagnostics:
#   Stage 1: build the analysis-year customer table and underestimator label
#   Stage 2: per-order features and 2-factor varimax factor analysis
#   Stage 3: K-means buying-style profiles and bootstrap prevalence CIs
#   Stage 4: baseline vs extended logistic models for underestimator
#   Stage 5: spend-per-order OLS regressions (full sample and solo account)
#   Stage 6: descriptive 2021 vs 2022 order-rate/prevalence check
#
# ------------------------------------------------------------------------------
# INPUTS, OUTPUTS AND HOW TO RUN (RStudio or terminal)
# ------------------------------------------------------------------------------
# Required inputs (working directory = repository root):
#   amazon-purchases.csv and survey.csv.
# amazon_merged.csv is NOT an input and is NOT needed to run the analysis.
#
# 1. MAIN ANALYSIS (RUN_FULL_MERGE_ONLY <- FALSE; default)
#    Runs stages 1-6 directly from amazon-purchases.csv and survey.csv (2021
#    analysis + descriptive 2022 check). It does not read or create
#    amazon_merged.csv.
#    - RStudio: keep RUN_FULL_MERGE_ONLY <- FALSE below and click Source /
#      Run All.
#    - Terminal: Rscript amazon_analysis.R
#
# 2. FULL-HISTORY ITEM-LEVEL MERGE -> amazon_merged.csv (optional, separate)
#    Equivalent to merge_datasets.R: joins ALL purchase years, item level,
#    with survey answers. It is an optional output, not a prerequisite.
#    - RStudio: change RUN_FULL_MERGE_ONLY to TRUE below, then click Source /
#      Run All. This runs ONLY the merge and stops.
#    - Terminal: Rscript amazon_analysis.R merge
#      Optional arguments: [purchases.csv] [survey.csv] [output.csv]
#    Set RUN_FULL_MERGE_ONLY back to FALSE to run the main analysis again.
#
# CSV outputs:
#   SAVE_CSVS (default FALSE, defined under "Shared helpers" below) controls
#   only the intermediate CSVs written by the analysis stages. With FALSE they
#   stay in memory (nothing written); with TRUE they are written (needed to
#   rebuild figures). SAVE_CSVS never creates amazon_merged.csv: that file is
#   produced only by mode 2 / the `merge` command.
#
# Other usage:
#   Rscript amazon_analysis.R 2022            # stages 1-5 for 2022 (skips stage 6)
#
# Required packages for the analysis: ggplot2, cluster.
# Optional package for the merge: data.table.
# ==============================================================================

# RStudio switch: set to TRUE and click Source / Run All to build
# amazon_merged.csv only (full-history item-level merge). Keep FALSE for the
# main analysis. Terminal equivalent: Rscript amazon_analysis.R merge
# (Can also be set before source(): RUN_FULL_MERGE_ONLY <- TRUE; source(...).)
if (!exists("RUN_FULL_MERGE_ONLY", inherits = FALSE)) {
  RUN_FULL_MERGE_ONLY <- FALSE
}

# ------------------------------------------------------------------------------
# Full-history merge helper (equivalent to merge_datasets.R)
# Run via RUN_FULL_MERGE_ONLY <- TRUE in RStudio, or
# Rscript amazon_analysis.R merge [purchases.csv] [survey.csv] [output.csv]
# ------------------------------------------------------------------------------
merge_full_history <- function(purchases_path = "amazon-purchases.csv",
                               survey_path = "survey.csv",
                               output_path = "amazon_merged.csv") {
  if (!requireNamespace("data.table", quietly = TRUE)) {
    stop("Package 'data.table' is required for the merge subcommand.")
  }
  suppressPackageStartupMessages(library(data.table))

  if (!file.exists(purchases_path)) stop("Purchases file not found: ", purchases_path)
  if (!file.exists(survey_path)) stop("Survey file not found: ", survey_path)

  read_raw <- function(path) {
    # Read everything as character so nothing is silently coerced, and keep
    # empty fields as "" (na.strings = character(0)).
    as.data.table(read.csv(
      path,
      check.names = FALSE,
      colClasses = "character",
      na.strings = character(0),
      comment.char = "",
      encoding = "UTF-8"
    ))
  }

  purchases <- read_raw(purchases_path)
  survey <- read_raw(survey_path)
  KEY <- "Survey ResponseID"

  if (!KEY %in% names(purchases)) stop("Purchases file is missing the key column")
  if (!KEY %in% names(survey)) stop("Survey file is missing the key column")

  if (anyDuplicated(survey[[KEY]])) {
    warning("duplicate survey ids found; keeping the first row per customer")
    survey <- unique(survey, by = KEY)
  }

  # x[y] is a left join that keeps y's (purchases) row order.
  merged <- survey[purchases, on = KEY]

  # Put purchase columns first, then the survey answers.
  survey_cols <- setdiff(names(survey), KEY)
  setcolorder(merged, c(names(purchases), survey_cols))

  matched_ids <- unique(purchases[[KEY]][purchases[[KEY]] %in% survey[[KEY]]])
  unmatched_ids <- unique(purchases[[KEY]][!purchases[[KEY]] %in% survey[[KEY]]])
  unmatched_rows <- sum(!purchases[[KEY]] %in% survey[[KEY]])
  cat(sprintf("purchase rows written  : %s\n", format(nrow(merged), big.mark = ",")))
  cat(sprintf("survey rows available  : %s\n", format(nrow(survey), big.mark = ",")))
  cat(sprintf("customers matched      : %s\n", format(length(matched_ids), big.mark = ",")))
  cat(sprintf("unmatched customers    : %s\n", format(length(unmatched_ids), big.mark = ",")))
  cat(sprintf("unmatched purchase rows: %s\n", format(unmatched_rows, big.mark = ",")))
  cat(sprintf("output                 : %s (%d survey columns added)\n",
              output_path, length(survey_cols)))

  fwrite(merged, output_path)
  invisible(merged)
}

# ------------------------------------------------------------------------------
# Shared helpers
# ------------------------------------------------------------------------------
# Set to TRUE before sourcing the script (or edit the default here) to write the
# generated CSV outputs. The stages pass results in memory; CSVs are only needed
# for report/make_figures.R and manual inspection. This controls only the
# analysis-stage CSVs, NOT amazon_merged.csv (see RUN_FULL_MERGE_ONLY above).
if (!exists("SAVE_CSVS", inherits = FALSE)) {
  SAVE_CSVS <- FALSE
}

write_output_csv <- function(x, file, row.names = TRUE) {
  if (isTRUE(SAVE_CSVS)) {
    write.csv(x, file, row.names = row.names)
  }
  invisible(NULL)
}

is_valid_year <- function(x) {
  is.numeric(x) && length(x) == 1 && !is.na(x) && is.finite(x) && x == floor(x)
}

normalise_year <- function(year) {
  year_num <- suppressWarnings(as.numeric(year))
  if (!is_valid_year(year_num)) {
    stop("Invalid year '", paste(year, collapse = ", "),
         "': expected a single whole integer year (e.g. 2021 or 2022)")
  }
  as.integer(year_num)
}

year_attr_matches <- function(x, year) {
  if (!is.data.frame(x)) return(FALSE)
  y <- attr(x, "year")
  if (is.null(y) || length(y) != 1 || is.na(y)) return(FALSE)
  y_num <- suppressWarnings(as.numeric(y))
  is_valid_year(y_num) && as.integer(y_num) == as.integer(year)
}

load_raw_inputs <- function(purchases_path = "amazon-purchases.csv",
                            survey_path = "survey.csv") {
  if (!file.exists(purchases_path)) {
    stop("Input file not found: ", purchases_path,
         " (run from the repository root containing the CSV)")
  }
  if (!file.exists(survey_path)) {
    stop("Input file not found: ", survey_path,
         " (run from the repository root containing the CSV)")
  }

  # check.names = FALSE keeps hyphens/spaces in survey headers; colClasses
  # "character" and na.strings = character(0) prevent silent type/quote changes.
  purchases_raw <- read.csv(
    purchases_path,
    check.names = FALSE,
    colClasses = "character",
    na.strings = character(0),
    comment.char = "",
    encoding = "UTF-8"
  )
  survey <- read.csv(
    survey_path,
    check.names = FALSE,
    colClasses = "character",
    na.strings = character(0),
    comment.char = "",
    encoding = "UTF-8"
  )

  if (anyDuplicated(survey[["Survey ResponseID"]])) {
    warning("duplicate survey ids found; keeping the first row per customer")
    survey <- survey[!duplicated(survey[["Survey ResponseID"]]), ]
  }

  list(purchases_raw = purchases_raw, survey = survey)
}

# ------------------------------------------------------------------------------
# Stage 1 — data construction: one year, customer aggregation, underestimator
# ------------------------------------------------------------------------------
stage_build_dataset <- function(year, raw) {
  year <- normalise_year(year)

  purchases_raw <- raw$purchases_raw
  survey <- raw$survey

  required_purchase_cols <- c(
    "Survey ResponseID", "Order Date", "Purchase Price Per Unit", "Quantity", "Category"
  )
  missing_purchase_cols <- setdiff(required_purchase_cols, names(purchases_raw))
  if (length(missing_purchase_cols) > 0) {
    stop("amazon-purchases.csv is missing required column(s): ",
         paste(missing_purchase_cols, collapse = ", "))
  }
  required_survey_cols <- c(
    "Survey ResponseID", "Q-amazon-use-how-oft", "Q-amazon-use-howmany",
    "Q-amazon-use-hh-size", "Q-life-changes", "Q-substance-use-cigarettes",
    "Q-substance-use-marijuana", "Q-substance-use-alcohol"
  )
  missing_survey_cols <- setdiff(required_survey_cols, names(survey))
  if (length(missing_survey_cols) > 0) {
    stop("survey.csv is missing required column(s): ",
         paste(missing_survey_cols, collapse = ", "))
  }
  if (anyDuplicated(survey[["Survey ResponseID"]])) {
    warning("duplicate survey ids found; keeping the first row per customer")
    survey <- survey[!duplicated(survey[["Survey ResponseID"]]), ]
  }

  order_year <- substr(purchases_raw[["Order Date"]], 1, 4)
  purchases <- purchases_raw[!is.na(order_year) & order_year == as.character(year), ]
  if (nrow(purchases) == 0) {
    stop("No purchase rows found for year ", year, " in amazon-purchases.csv")
  }

  # Keep only the purchase columns used by stages 1 and 2; do not attach survey
  # answers to every item row (survey answers are merged onto the customer summary).
  purchases <- purchases[, required_purchase_cols, drop = FALSE]
  merged <- purchases

  unmatched_rows <- !merged[["Survey ResponseID"]] %in% survey[["Survey ResponseID"]]
  if (any(unmatched_rows)) {
    warning(sprintf(
      "%d purchase row(s) (%d unique customer(s)) have no matching survey response",
      sum(unmatched_rows), length(unique(merged[["Survey ResponseID"]][unmatched_rows]))
    ))
  }

  id <- merged[["Survey ResponseID"]]
  order_date <- merged[["Order Date"]]
  category <- merged[["Category"]]

  n_items_tab <- table(id)

  # Glue ID and date together so each day counts as 1 order even if multiple items were bought.
  uniq_date <- !duplicated(paste(id, order_date, sep = "|"))
  n_orders_tab <- table(id[uniq_date])

  has_cat <- !is.na(category) & category != ""
  uniq_cat <- !duplicated(paste(id[has_cat], category[has_cat], sep = "|"))
  n_cats_tab <- table(id[has_cat][uniq_cat])

  items_summary <- data.frame(
    "Survey ResponseID" = names(n_items_tab),
    n_items = as.integer(n_items_tab),
    # Blank/missing Category is unknown, not zero variety, so customers with no
    # nonblank category rows keep n_categories = NA_integer_.
    n_categories = as.integer(n_cats_tab[names(n_items_tab)]),
    n_orders = as.integer(n_orders_tab[names(n_items_tab)]),
    check.names = FALSE,
    stringsAsFactors = FALSE
  )

  customers <- merge(items_summary, survey, by = "Survey ResponseID",
                     all.x = TRUE, sort = FALSE)
  customers$orders_per_month <- customers$n_orders / 12

  # "More than 10 times per month" has no upper limit, so it stays NA.
  # Exact boundary values (e.g. orders_per_month == 5.0) are conservatively
  # treated as NOT exceeding the reported bracket upper edge (strict >).
  reported_often <- customers[["Q-amazon-use-how-oft"]]
  customers$reported_often <- reported_often
  customers$reported_upper <- ifelse(
    reported_often == "Less than 5 times per month", 5,
    ifelse(reported_often == "5 - 10 times per month", 10, NA_real_)
  )
  customers$underestimator <- ifelse(
    is.na(customers$reported_upper),
    NA_integer_,
    as.integer(customers$orders_per_month > customers$reported_upper)
  )

  # Plot actual orders vs. the 5 and 10 cutoffs so we can visually see the
  # underestimator tails.
  plot_df <- customers
  plot_df$reported_often <- factor(
    plot_df$reported_often,
    levels = c("Less than 5 times per month", "5 - 10 times per month",
               "More than 10 times per month")
  )

  p_freq <- ggplot(plot_df, aes(x = orders_per_month)) +
    geom_histogram(binwidth = 0.5, boundary = 0, closed = "right",
                   fill = "#4C78A8", color = "white") +
    geom_vline(data = data.frame(
      reported_often = factor(c("Less than 5 times per month", "5 - 10 times per month"),
                              levels = levels(plot_df$reported_often)),
      cutoff = c(5, 10)
    ), aes(xintercept = cutoff), linetype = "dashed",
    color = "#E45756", linewidth = 0.9) +
    facet_wrap(~ reported_often, ncol = 1, scales = "free_y") +
    coord_cartesian(xlim = c(0, 20)) +
    labs(
      title = paste0("Actual monthly orders vs. self-reported frequency (", year, ")"),
      subtitle = "Dashed red lines mark the upper bound where customers become underestimators",
      x = "Actual orders per month (n_orders / 12)",
      y = "Number of customers"
    ) +
    theme_minimal()
  print(p_freq)

  # Blank/NA means the question was not answered -> NA_integer_ rather than 0.
  solo_flag <- function(x) {
    out <- ifelse(!is.na(x) & x != "", as.integer(x == "1 (just me!)"), NA_integer_)
    as.integer(out)
  }
  customers$solo_account <- solo_flag(customers[["Q-amazon-use-howmany"]])
  customers$solo_household <- solo_flag(customers[["Q-amazon-use-hh-size"]])

  # Q-life-changes is multi-select (comma-separated labels); blank means none of
  # the listed changes, and true NA stays NA.
  life_changes <- customers[["Q-life-changes"]]
  customers$lost_job <- ifelse(is.na(life_changes), NA_integer_,
                               as.integer(grepl("Lost a job", life_changes)))
  customers$divorce <- ifelse(is.na(life_changes), NA_integer_,
                              as.integer(grepl("Divorce", life_changes)))
  customers$moved <- ifelse(is.na(life_changes), NA_integer_,
                            as.integer(grepl("Moved place of residence", life_changes)))
  customers$had_child <- ifelse(is.na(life_changes), NA_integer_,
                                as.integer(grepl("Had a child", life_changes)))
  customers$pregnant <- ifelse(is.na(life_changes), NA_integer_,
                               as.integer(grepl("Became pregnant", life_changes)))

  # Group major negative events vs. moving/family changes so cells aren't too sparse.
  customers$negative_shock <- ifelse(
    is.na(life_changes), NA_integer_,
    as.integer(customers$lost_job == 1 | customers$divorce == 1)
  )
  customers$logistical_shock <- ifelse(
    is.na(life_changes), NA_integer_,
    as.integer(customers$moved == 1 | customers$had_child == 1 | customers$pregnant == 1)
  )

  # Substance use: "Yes" -> 1, "Prefer not to say" or true NA -> NA_integer_,
  # all other answers (including stopped in recent past) -> 0.
  substance_flag <- function(x) {
    out <- ifelse(!is.na(x) & x == "Yes", 1L, 0L)
    out[is.na(x) | (!is.na(x) & x == "Prefer not to say")] <- NA_integer_
    as.integer(out)
  }
  customers$current_smoker <- substance_flag(customers[["Q-substance-use-cigarettes"]])
  customers$current_marijuana <- substance_flag(customers[["Q-substance-use-marijuana"]])
  customers$current_alcohol <- substance_flag(customers[["Q-substance-use-alcohol"]])

  attr(merged, "year") <- year
  attr(customers, "year") <- year
  write_output_csv(merged, paste0("amazon_", year, ".csv"), row.names = FALSE)
  write_output_csv(customers, paste0("customers_", year, ".csv"), row.names = FALSE)

  cat("Year:", year, "| Customers:", nrow(customers), "| Orders:", sum(customers$n_orders), "\n")
  cat("Survey respondents with no purchases in", year, ":",
      sum(!survey[["Survey ResponseID"]] %in% unique(merged[["Survey ResponseID"]])), "\n")
  print(table(customers$underestimator, useNA = "ifany"))

  list(merged = merged, customers = customers)
}

# ------------------------------------------------------------------------------
# Stage 2 — per-order features and factor analysis
# ------------------------------------------------------------------------------
stage_features <- function(year, merged, customers) {
  year <- normalise_year(year)

  # Validation mirroring the original stage guards.
  required_merged_cols <- c(
    "Survey ResponseID", "Order Date", "Purchase Price Per Unit", "Quantity", "Category"
  )
  if (!is.data.frame(merged) || nrow(merged) == 0 ||
      !all(required_merged_cols %in% names(merged))) {
    missing_merged <- if (is.data.frame(merged)) {
      setdiff(required_merged_cols, names(merged))
    } else {
      required_merged_cols
    }
    suffix <- if (length(missing_merged) > 0) {
      paste0(" (missing: ", paste(missing_merged, collapse = ", "), ")")
    } else {
      ""
    }
    stop("Stage 1 did not produce a valid `merged` table for year ", year, suffix)
  }
  if (!is.data.frame(customers) || !"Survey ResponseID" %in% names(customers)) {
    stop("Stage 1 did not produce a valid `customers` table for year ", year)
  }
  if (!setequal(unique(merged[["Survey ResponseID"]]), customers[["Survey ResponseID"]])) {
    stop("Customer IDs in `merged` and `customers` do not align for year ", year)
  }

  items <- merged
  items$price <- suppressWarnings(as.numeric(items[["Purchase Price Per Unit"]]))
  if (any(is.na(items$price))) {
    stop("Failed to parse numeric 'Purchase Price Per Unit' for ",
         sum(is.na(items$price)), " item row(s) in year ", year)
  }
  items$quantity <- suppressWarnings(as.numeric(items$Quantity))
  if (any(is.na(items$quantity))) {
    stop("Failed to parse numeric 'Quantity' for ",
         sum(is.na(items$quantity)), " item row(s) in year ", year)
  }
  items$order_date <- tryCatch(
    as.Date(items[["Order Date"]]),
    error = function(e) {
      stop("Failed to parse 'Order Date' as dates in year ", year, ": ", conditionMessage(e))
    }
  )
  if (any(is.na(items$order_date))) {
    stop("Failed to parse 'Order Date' as dates for ",
         sum(is.na(items$order_date)), " item row(s) in year ", year)
  }
  items$item_total <- items$price * items$quantity
  # Unit convention: item counts/price stats are per item row, while
  # order_spend = price * quantity; `mean_item_price` in `orders` is therefore
  # the average unit price per item row, not total spend per row.
  # We picked $15 as a rough cutoff for cheap everyday purchases.
  items$cheap <- as.numeric(items$price < 15)
  items$customer_id <- items[["Survey ResponseID"]]

  order_key <- paste(items$customer_id, items$order_date, sep = "|")

  # rowsum() is much faster than aggregate() when grouping ~200k orders.
  order_sums <- rowsum(
    cbind(
      n_item_rows = 1,
      price_sum = items$price,
      order_spend = items$item_total,
      cheap_sum = items$cheap
    ),
    group = order_key,
    reorder = FALSE,
    na.rm = TRUE
  )

  has_cat <- !is.na(items$Category) & items$Category != ""
  cat_key <- paste(order_key[has_cat], items$Category[has_cat], sep = "|")
  uniq_cat_orders <- order_key[has_cat][!duplicated(cat_key)]
  cat_counts <- table(uniq_cat_orders)
  orders_with_cat <- unique(order_key[has_cat])

  first_idx <- !duplicated(order_key)
  ok <- order_key[first_idx]
  orders <- data.frame(
    customer_id = items$customer_id[first_idx],
    order_date = items$order_date[first_idx],
    n_item_rows = order_sums[ok, "n_item_rows"],
    order_spend = order_sums[ok, "order_spend"],
    n_categories = as.numeric(cat_counts[ok]),
    mean_item_price = order_sums[ok, "price_sum"] / order_sums[ok, "n_item_rows"],
    pct_cheap = order_sums[ok, "cheap_sum"] / order_sums[ok, "n_item_rows"],
    stringsAsFactors = FALSE
  )
  # Orders whose item rows all have blank/missing Category keep n_categories =
  # NA_real_ (unknown variety, not zero).
  orders$n_categories[!ok %in% orders_with_cat] <- NA_real_
  orders <- orders[order(orders$customer_id, orders$order_date), ]
  write_output_csv(orders, paste0("orders_", year, ".csv"), row.names = FALSE)

  order_features <- data.frame(
    customer_id = sort(unique(orders$customer_id)),
    stringsAsFactors = FALSE
  )

  order_features$avg_spend_per_order <- as.numeric(
    tapply(orders$order_spend, orders$customer_id, mean, na.rm = TRUE)[order_features$customer_id]
  )
  order_features$items_per_order <- as.numeric(
    tapply(orders$n_item_rows, orders$customer_id, mean, na.rm = TRUE)[order_features$customer_id]
  )
  order_features$categories_per_order <- as.numeric(
    tapply(orders$n_categories, orders$customer_id, mean, na.rm = TRUE)[order_features$customer_id]
  )
  order_features$categories_per_order[is.nan(order_features$categories_per_order)] <- NA_real_

  order_features$avg_item_price <- as.numeric(
    tapply(items$price, items$customer_id, mean, na.rm = TRUE)[order_features$customer_id]
  )
  # SD is undefined for 1-item customers, so sd_item_price stays NA for them.
  order_features$sd_item_price <- as.numeric(
    tapply(items$price, items$customer_id, sd, na.rm = TRUE)[order_features$customer_id]
  )
  order_features$pct_cheap_items <- as.numeric(
    tapply(items$cheap, items$customer_id, mean, na.rm = TRUE)[order_features$customer_id]
  )

  feature_vars <- c(
    "avg_spend_per_order", "items_per_order", "categories_per_order",
    "avg_item_price", "sd_item_price", "pct_cheap_items"
  )

  # 1-item customers have NA for sd_item_price (and customers with only
  # unknown-category orders have NA categories_per_order), so we drop them just
  # for fitting FA.
  items_per_customer <- table(items$customer_id)
  cat("Customers with 1 item (excluded from FA):", sum(items_per_customer == 1), "\n")
  features_complete <- order_features[complete.cases(order_features[, feature_vars]), ]
  cat("Complete FA rows:", nrow(features_complete), "of", nrow(order_features),
      "customers (excluded:", nrow(order_features) - nrow(features_complete), ")\n")
  if (nrow(features_complete) == 0) {
    stop("No complete customer feature rows available for factor analysis in year ", year)
  }
  feature_sds <- vapply(features_complete[, feature_vars], sd, numeric(1))
  if (any(!is.finite(feature_sds) | feature_sds == 0)) {
    bad_vars <- feature_vars[!is.finite(feature_sds) | feature_sds == 0]
    stop("Cannot run factor analysis: zero-variance feature column(s): ",
         paste(bad_vars, collapse = ", "))
  }
  X <- scale(as.matrix(features_complete[, feature_vars]))

  print(round(cor(X), 2))

  # 2 factors with varimax keeps price level and basket variety clearly separated;
  # cutoff = 0.40 is used to highlight the variables that actually matter.
  fa2 <- factanal(X, factors = 2, rotation = "varimax", scores = "regression")
  print(fa2$loadings, cutoff = 0.40)
  cat("Factor analysis uniquenesses:\n")
  print(round(fa2$uniquenesses, 3))
  if (!is.null(fa2$STATISTIC) && !is.null(fa2$PVAL)) {
    cat("Factor analysis test statistic:", round(fa2$STATISTIC, 3),
        "| df:", fa2$dof, "| p-value:", round(fa2$PVAL, 4), "\n")
  } else {
    cat("Factor analysis test statistic: not available\n")
  }

  var2 <- colSums(fa2$loadings^2) / ncol(X)
  cat("Variance explained (Factor 1, Factor 2, Total):", round(c(var2, sum(var2)), 3), "\n")

  scores <- as.data.frame(fa2$scores)
  names(scores) <- c("factor1", "factor2")
  scores$customer_id <- features_complete$customer_id

  features <- merge(order_features, scores, by = "customer_id",
                    all.x = TRUE, sort = FALSE)
  attr(features, "year") <- year
  write_output_csv(features, paste0("features_", year, ".csv"), row.names = FALSE)

  list(orders = orders, features = features, fa2 = fa2,
       order_features = order_features, features_complete = features_complete)
}

# ------------------------------------------------------------------------------
# Stage 3 — K-means buying-style profiles and bootstrap prevalence CIs
# ------------------------------------------------------------------------------
stage_clustering <- function(year, customers, features) {
  year <- normalise_year(year)

  feat_ok <- year_attr_matches(features, year)
  cust_ok <- year_attr_matches(customers, year)
  if (!(feat_ok && cust_ok &&
        setequal(customers[["Survey ResponseID"]], features$customer_id))) {
    stop("Stage 3 requires features and customers aligned for year ", year)
  }

  feature_vars <- c(
    "avg_spend_per_order", "items_per_order", "categories_per_order",
    "avg_item_price", "sd_item_price", "pct_cheap_items"
  )
  required_customer_cols <- c("Survey ResponseID", "n_orders", "underestimator",
                              "solo_account", "solo_household")
  missing_customer_cols <- setdiff(required_customer_cols, names(customers))
  missing_feature_cols <- setdiff(c("customer_id", feature_vars), names(features))
  if (length(missing_customer_cols) > 0) {
    stop("Stage 3: customers table is missing required column(s): ",
         paste(missing_customer_cols, collapse = ", "))
  }
  if (length(missing_feature_cols) > 0) {
    stop("Stage 3: features table is missing required column(s): ",
         paste(missing_feature_cols, collapse = ", "))
  }

  cust_flags <- customers[, required_customer_cols]
  names(cust_flags)[1] <- "customer_id"
  merged_feat <- merge(features, cust_flags, by = "customer_id",
                       all.x = TRUE, sort = FALSE)

  clust_data <- merged_feat[complete.cases(merged_feat[, feature_vars]), ]
  if (nrow(clust_data) == 0) {
    stop("Stage 3: no complete customer feature rows available for clustering in year ", year, ".")
  }
  if (nrow(clust_data) < 6) {
    stop("Stage 3: need at least 6 complete customers to evaluate K = 1..6; found ",
         nrow(clust_data), ".")
  }
  # Scale first because avg_spend_per_order is in dollars while pct_cheap_items is 0-1.
  X_scaled <- scale(as.matrix(clust_data[, feature_vars]))
  n_distinct_rows <- nrow(unique(X_scaled))
  if (n_distinct_rows < 6) {
    stop("Stage 3: need at least 6 distinct complete customer feature rows to evaluate K = 1..6; found ",
         n_distinct_rows, ".")
  }

  set.seed(16487)
  wcss <- numeric(6)
  for (k in 1:6) {
    wcss[k] <- suppressWarnings(kmeans(X_scaled, centers = k, nstart = 25))$tot.withinss
  }

  elbow_df <- data.frame(K = 1:6, WCSS = wcss)
  p_elbow <- ggplot(elbow_df, aes(x = K, y = WCSS)) +
    geom_line(color = "#4C78A8", linewidth = 1) +
    geom_point(size = 3, color = "#4C78A8") +
    scale_x_continuous(breaks = 1:6) +
    labs(
      title = "K-means Elbow Plot on Standardized Buying Features",
      subtitle = "K = 3 chosen for interpretability; WCSS and silhouette diagnostics printed below",
      x = "Number of clusters (K)",
      y = "Total within-cluster sum of squares"
    ) +
    theme_minimal()
  print(p_elbow)

  # Compare mean silhouette widths for K = 2..5 alongside the chosen K = 3.
  # Reseed before each fit so every K uses the same reproducible starts and
  # K = 3 matches the km3 fit below.
  sil_compare <- data.frame(K = 2:5, MeanSilhouette = NA_real_)
  for (k in 2:5) {
    set.seed(16487)
    km_k <- suppressWarnings(kmeans(X_scaled, centers = k, nstart = 50))
    sil_k <- silhouette(km_k$cluster, dist(X_scaled))
    sil_compare$MeanSilhouette[sil_compare$K == k] <- round(mean(sil_k[, "sil_width"]), 3)
  }
  cat("Mean silhouette widths by K:\n")
  print(sil_compare, row.names = FALSE)

  # K = 3 chosen for interpretability (see WCSS and silhouette diagnostics);
  # nstart = 50 avoids bad random starts.
  K <- 3
  set.seed(16487)
  km3 <- suppressWarnings(kmeans(X_scaled, centers = K, nstart = 50))
  clust_data$cluster <- km3$cluster

  if (K >= 2) {
    sil_km3 <- silhouette(km3$cluster, dist(X_scaled))
    cat("Mean silhouette width (K = 3):", round(mean(sil_km3[, "sil_width"]), 3), "\n")
  }

  profiles <- aggregate(clust_data[, feature_vars],
                        by = list(cluster = clust_data$cluster), FUN = mean)
  profiles$n <- as.numeric(table(clust_data$cluster)[as.character(profiles$cluster)])
  print(round(profiles[, -1], 2))

  # Identify cluster profiles dynamically by centroid means so labels stay right
  # if K-means renumbers clusters.
  if (K != 3 || nrow(profiles) != 3) {
    stop("Stage 3: expected 3 non-empty clusters for profile labeling, found ",
         nrow(profiles), ".")
  }
  high_ticket_id <- profiles$cluster[which.max(profiles$avg_item_price)]
  rem_clusters <- profiles[profiles$cluster != high_ticket_id, ]
  high_var_id <- rem_clusters$cluster[which.max(rem_clusters$items_per_order)]
  routine_id <- setdiff(profiles$cluster, c(high_ticket_id, high_var_id))
  if (length(routine_id) != 1) {
    stop("Stage 3: could not uniquely identify the remaining cluster (length ",
         length(routine_id), ").")
  }
  cluster_order <- c(high_ticket_id, high_var_id, routine_id)

  # Compute annual spend and order share by cluster so commercial takeaways live
  # in the code.
  clust_data$total_spend <- clust_data$n_orders * clust_data$avg_spend_per_order
  rev_by_cl <- tapply(clust_data$total_spend, clust_data$cluster, sum)
  ord_by_cl <- tapply(clust_data$n_orders, clust_data$cluster, sum)
  non_high_ticket_ids <- as.character(c(high_var_id, routine_id))
  cat(sprintf("High-variety cheap + everyday clusters (IDs %s) share of clustered revenue: %.1f%% ($%.0f of $%.0f) | share of orders: %.1f%%\n",
              paste(c(high_var_id, routine_id), collapse = " and "),
              100 * sum(rev_by_cl[non_high_ticket_ids]) / sum(rev_by_cl),
              sum(rev_by_cl[non_high_ticket_ids]), sum(rev_by_cl),
              100 * sum(ord_by_cl[non_high_ticket_ids]) / sum(ord_by_cl)))

  # 2,000 bootstrap resamples runs fast and gives stable 95% confidence intervals.
  bootstrap_share_ci <- function(x, B = 2000) {
    x <- x[!is.na(x)]
    n <- length(x)
    if (n == 0) return(c(Share = NA, Lower = NA, Upper = NA, N = 0))
    boot_vals <- numeric(B)
    for (b in 1:B) {
      boot_vals[b] <- mean(x[sample.int(n, size = n, replace = TRUE)])
    }
    ci <- quantile(boot_vals, c(0.025, 0.975))
    c(Share = mean(x), Lower = as.numeric(ci[1]), Upper = as.numeric(ci[2]), N = n)
  }

  sample_names <- c("Full", "Solo_account", "Solo_account_household")
  sample_masks <- list(
    Full = rep(TRUE, nrow(clust_data)),
    Solo_account = !is.na(clust_data$solo_account) & clust_data$solo_account == 1,
    Solo_account_household = !is.na(clust_data$solo_account) & clust_data$solo_account == 1 &
      !is.na(clust_data$solo_household) & clust_data$solo_household == 1
  )

  set.seed(124)
  shares <- data.frame()
  for (sname in sample_names) {
    sub <- clust_data[sample_masks[[sname]], ]
    for (cl in 1:K) {
      res <- bootstrap_share_ci(sub$underestimator[sub$cluster == cl])
      shares <- rbind(shares, data.frame(
        Sample = sname,
        Cluster = cl,
        N = as.integer(res["N"]),
        UnderestimatorShare = round(res["Share"], 3),
        Lower = round(res["Lower"], 3),
        Upper = round(res["Upper"], 3)
      ))
    }
  }
  # `N` is the count of defined outcomes in the cluster/sample (`underestimator` NA
  # excluded). The bootstrap CIs are within-cluster percentile intervals over
  # those defined outcomes only; they ignore cluster-assignment and factor-analysis
  # uncertainty, and small solo + household cells may be coarse.
  print(shares, row.names = FALSE)

  shares$ClusterLabel <- factor(
    shares$Cluster,
    levels = cluster_order,
    labels = paste0("Cluster ", cluster_order, "\n",
                    c("(High-ticket)", "(High-variety cheap)", "(Everyday / remaining)"))
  )
  shares$SampleLabel <- factor(
    shares$Sample,
    levels = c("Full", "Solo_account", "Solo_account_household"),
    labels = c("Full sample", "Solo account", "Solo account + household")
  )

  ht_pct <- round(100 * shares$UnderestimatorShare[
    shares$Sample == "Full" & shares$Cluster == high_ticket_id], 1)
  other_pct <- range(round(100 * shares$UnderestimatorShare[
    shares$Sample == "Full" & shares$Cluster != high_ticket_id], 1))

  p_shares <- ggplot(shares, aes(x = ClusterLabel, y = 100 * UnderestimatorShare,
                                 color = SampleLabel)) +
    geom_point(position = position_dodge(width = 0.4), size = 3) +
    geom_errorbar(aes(ymin = 100 * Lower, ymax = 100 * Upper),
                  position = position_dodge(width = 0.4), width = 0.2, linewidth = 0.8) +
    labs(
      title = "Underestimator Rate by Buying Style (with 95% Bootstrap CIs)",
      subtitle = paste0("High-ticket profile underestimation: ", ht_pct,
                        "% vs. other profiles: ", other_pct[1], "%-", other_pct[2], "%"),
      x = NULL,
      y = "Underestimators (%)",
      color = "Sample"
    ) +
    theme_minimal()
  print(p_shares)

  write_output_csv(data.frame(customer_id = clust_data$customer_id, cluster = clust_data$cluster),
                   paste0("clusters_", year, ".csv"), row.names = FALSE)
  write_output_csv(profiles, paste0("cluster_profiles_", year, ".csv"), row.names = FALSE)
  write_output_csv(shares, paste0("cluster_shares_", year, ".csv"), row.names = FALSE)

  list(clust_data = clust_data, profiles = profiles, shares = shares,
       cluster_order = cluster_order, wcss = wcss, sil_compare = sil_compare)
}

# ------------------------------------------------------------------------------
# Stage 4 — baseline vs extended logistic models for underestimator
# ------------------------------------------------------------------------------
stage_classification <- function(year, customers, features) {
  year <- normalise_year(year)

  feat_ok <- year_attr_matches(features, year)
  cust_ok <- year_attr_matches(customers, year)
  if (!(feat_ok && cust_ok &&
        setequal(customers[["Survey ResponseID"]], features$customer_id))) {
    stop("Stage 4 requires features and customers aligned for year ", year)
  }

  model_vars <- c(
    "underestimator", "Q-amazon-use-howmany", "Q-amazon-use-hh-size",
    "Q-demos-age", "Q-demos-income", "Q-demos-education", "Q-demos-gender",
    "negative_shock", "logistical_shock",
    "current_smoker", "current_marijuana", "current_alcohol",
    "factor1", "factor2"
  )
  required_customer_cols <- c("Survey ResponseID", setdiff(model_vars, c("factor1", "factor2")))
  missing_customer_cols <- setdiff(required_customer_cols, names(customers))
  missing_feature_cols <- setdiff(c("customer_id", "factor1", "factor2"), names(features))
  if (length(missing_customer_cols) > 0) {
    stop("Stage 4: customers table is missing required column(s): ",
         paste(missing_customer_cols, collapse = ", "))
  }
  if (length(missing_feature_cols) > 0) {
    stop("Stage 4: features table is missing required column(s): ",
         paste(missing_feature_cols, collapse = ", "))
  }

  feat_scores <- features[, c("customer_id", "factor1", "factor2")]
  names(feat_scores)[1] <- "Survey ResponseID"
  class_data <- merge(customers, feat_scores, by = "Survey ResponseID",
                      all.x = TRUE, sort = FALSE)

  n_input <- nrow(class_data)
  missing_under <- is.na(class_data$underestimator)
  other_vars <- setdiff(model_vars, "underestimator")
  missing_controls <- !missing_under & !complete.cases(class_data[, other_vars, drop = FALSE])
  pct_input <- function(x) if (n_input == 0) 0 else round(100 * x / n_input, 1)
  cat("Complete-case filtering (year ", year, "): ", n_input,
      " customers before filtering\n", sep = "")
  cat("  Dropped - missing/undefined underestimator (includes '>10/month'): ",
      sum(missing_under), " (", pct_input(sum(missing_under)), "%)\n", sep = "")
  cat("  Dropped - missing controls or factor scores: ",
      sum(missing_controls), " (", pct_input(sum(missing_controls)), "%)\n", sep = "")

  dat <- class_data[complete.cases(class_data[, model_vars]), ]
  if (nrow(dat) == 0) {
    stop("Stage 4: no complete classification rows remain for year ", year, ".")
  }
  dat$Y <- factor(ifelse(dat$underestimator == 1, "Yes", "No"), levels = c("No", "Yes"))
  dat$howmany <- factor(dat[["Q-amazon-use-howmany"]])
  dat$hh_size <- factor(dat[["Q-amazon-use-hh-size"]])
  dat$age <- factor(dat[["Q-demos-age"]])
  dat$income <- factor(dat[["Q-demos-income"]])
  dat$education <- factor(dat[["Q-demos-education"]])

  # Very few people picked "Prefer not to say" for gender, so merge with "Other".
  gender_raw <- dat[["Q-demos-gender"]]
  dat$gender <- factor(ifelse(gender_raw == "Prefer not to say", "Other", gender_raw))

  cat("Complete classification sample: n =", nrow(dat),
      "| Yes =", sum(dat$Y == "Yes"), paste0("(", round(100 * mean(dat$Y == "Yes"), 1), "%)"),
      "| No =", sum(dat$Y == "No"), paste0("(", round(100 * mean(dat$Y == "No"), 1), "%)\n"))

  # Stratified 75/25 split keeps roughly the same underestimator rate in train and test.
  set.seed(16487)
  train_index <- c()
  for (cls in levels(dat$Y)) {
    cls_rows <- which(dat$Y == cls)
    train_index <- c(train_index, sample(cls_rows, size = floor(0.75 * length(cls_rows))))
  }
  train_dat <- dat[train_index, ]
  test_dat <- dat[-train_index, ]
  train_dat$Y <- droplevels(train_dat$Y)
  test_dat$Y <- droplevels(test_dat$Y)
  if (nrow(train_dat) == 0 || nrow(test_dat) == 0) {
    stop("Stage 4: stratified split produced an empty train or test set for year ",
         year, ".")
  }
  cat("Train:", nrow(train_dat), "| Test:", nrow(test_dat),
      "| Test positives:", sum(test_dat$Y == "Yes"), "\n")

  classification_metrics <- function(actual, predicted) {
    na_metrics <- c(Accuracy = NA_real_, Sensitivity = NA_real_, Specificity = NA_real_,
                    Precision = NA_real_, F1 = NA_real_)
    if (length(actual) == 0 || length(predicted) == 0) return(na_metrics)
    cm <- table(
      Actual = factor(actual, levels = c("No", "Yes")),
      Predicted = factor(predicted, levels = c("No", "Yes"))
    )
    if (sum(cm) == 0) return(na_metrics)
    tn <- cm[1, 1]; fp <- cm[1, 2]; fn <- cm[2, 1]; tp <- cm[2, 2]
    acc <- (tp + tn) / sum(cm)
    sens <- if ((tp + fn) == 0) NA_real_ else tp / (tp + fn)
    spec <- if ((tn + fp) == 0) NA_real_ else tn / (tn + fp)
    prec <- if ((tp + fp) == 0) NA_real_ else tp / (tp + fp)
    f1 <- if (is.na(prec) || is.na(sens)) NA_real_ else if ((prec + sens) == 0) 0 else 2 * prec * sens / (prec + sens)
    c(Accuracy = acc, Sensitivity = sens, Specificity = spec, Precision = prec, F1 = f1)
  }

  compute_roc <- function(actual, prob) {
    if (length(actual) == 0 || length(prob) == 0) return(NULL)
    keep <- !is.na(actual) & !is.na(prob)
    actual <- actual[keep]
    prob <- prob[keep]
    if (length(actual) == 0) return(NULL)
    actual_bin <- ifelse(actual == "Yes", 1, 0)
    if (sum(actual_bin == 1) == 0 || sum(actual_bin == 0) == 0) return(NULL)
    roc_t <- sort(unique(c(-Inf, prob, Inf)))
    fpr <- numeric(length(roc_t))
    tpr <- numeric(length(roc_t))
    for (i in seq_along(roc_t)) {
      pred_i <- ifelse(prob >= roc_t[i], 1, 0)
      tpr[i] <- sum(pred_i == 1 & actual_bin == 1) / sum(actual_bin == 1)
      fpr[i] <- sum(pred_i == 1 & actual_bin == 0) / sum(actual_bin == 0)
    }
    ord <- order(fpr, tpr)
    data.frame(FPR = fpr[ord], TPR = tpr[ord])
  }

  compute_auc <- function(roc_df) {
    if (is.null(roc_df) || !is.data.frame(roc_df) || nrow(roc_df) < 2) return(NA_real_)
    auc <- 0
    for (i in 1:(nrow(roc_df) - 1)) {
      auc <- auc + (roc_df$FPR[i + 1] - roc_df$FPR[i]) *
        (roc_df$TPR[i] + roc_df$TPR[i + 1]) / 2
    }
    auc
  }

  # Drop single-level factors only for degenerate samples (e.g. tiny fixtures or
  # a split where a category is absent); on the real data this keeps every term.
  model_formula <- function(response, terms, data) {
    keep <- vapply(terms, function(tm) {
      vals <- data[[tm]]
      if (is.null(vals)) return(FALSE)
      if (is.factor(vals) || is.character(vals)) {
        return(length(unique(vals[!is.na(vals)])) >= 2)
      }
      TRUE
    }, logical(1))
    reformulate(terms[keep], response = response)
  }

  baseline_terms <- c("howmany", "hh_size", "age", "income", "education", "gender")
  extended_terms <- c(
    baseline_terms, "negative_shock", "logistical_shock", "current_smoker",
    "current_marijuana", "current_alcohol", "factor1", "factor2"
  )
  baseline_formula <- model_formula("Y", baseline_terms, train_dat)
  extended_formula <- model_formula("Y", extended_terms, train_dat)

  logit_base <- suppressWarnings(glm(baseline_formula, data = train_dat, family = binomial))
  logit_ext <- suppressWarnings(glm(extended_formula, data = train_dat, family = binomial))

  prob_base <- predict(logit_base, newdata = test_dat, type = "response")
  prob_ext <- predict(logit_ext, newdata = test_dat, type = "response")
  pred_base <- ifelse(prob_base >= 0.5, "Yes", "No")
  pred_ext <- ifelse(prob_ext >= 0.5, "Yes", "No")

  # Refit extended model on solo accounts only (drop howmany since everyone here
  # is "1 (just me!)").
  solo_terms <- c(
    "hh_size", "age", "income", "education", "gender",
    "negative_shock", "logistical_shock", "current_smoker", "current_marijuana",
    "current_alcohol", "factor1", "factor2"
  )
  solo_train <- train_dat[train_dat$howmany == "1 (just me!)", ]
  solo_test <- test_dat[test_dat$howmany == "1 (just me!)", ]
  solo_formula <- model_formula("Y", solo_terms, solo_train)
  solo_auc <- NA_real_
  solo_prob <- NULL
  logit_ext_solo <- NULL
  solo_train_ok <- nrow(solo_train) > 0 &&
    any(solo_train$Y == "Yes") && any(solo_train$Y == "No")
  solo_test_ok <- nrow(solo_test) > 0 &&
    any(solo_test$Y == "Yes") && any(solo_test$Y == "No")
  if (!solo_train_ok || !solo_test_ok) {
    cat("Solo-account extended model skipped: solo_train rows =", nrow(solo_train),
        "| both classes in solo_train =", solo_train_ok,
        "| solo_test rows =", nrow(solo_test),
        "| both classes in solo_test =", solo_test_ok, "\n")
  } else {
    logit_ext_solo <- tryCatch(
      suppressWarnings(glm(solo_formula, data = solo_train, family = binomial)),
      error = function(e) {
        cat("Solo-account extended model failed:", conditionMessage(e), "\n")
        NULL
      }
    )
    if (!is.null(logit_ext_solo)) {
      solo_prob <- predict(logit_ext_solo, newdata = solo_test, type = "response")
    }
  }

  method_names <- c("Logistic baseline", "Logistic extended")
  pred_list <- list(pred_base, pred_ext)
  prob_list <- list(prob_base, prob_ext)

  results <- data.frame()
  for (i in seq_along(method_names)) {
    m <- classification_metrics(test_dat$Y, pred_list[[i]])
    auc_i <- compute_auc(compute_roc(test_dat$Y, prob_list[[i]]))
    results <- rbind(results, data.frame(
      Method = method_names[i], n_test = nrow(test_dat),
      Accuracy = round(m["Accuracy"], 3), Sensitivity = round(m["Sensitivity"], 3),
      Specificity = round(m["Specificity"], 3), Precision = round(m["Precision"], 3),
      F1 = round(m["F1"], 3), AUC = round(auc_i, 3), row.names = NULL
    ))
  }
  print(results, row.names = FALSE)

  # Exploratory/descriptive table only: evaluated on the single 75/25 test split
  # and NOT used to select an operating cutoff. No cross-validation or validation
  # split is performed. Default 0.5 often flags very few positives when positives
  # are a minority; its accuracy is largely the majority-class ("No") rate.
  thresholds <- c(0.1, 0.2, 0.3, 0.5)
  threshold_results <- data.frame()
  for (i in seq_along(method_names)) {
    for (t in thresholds) {
      pred_t <- ifelse(prob_list[[i]] >= t, "Yes", "No")
      m <- classification_metrics(test_dat$Y, pred_t)
      threshold_results <- rbind(threshold_results, data.frame(
        Method = method_names[i], Threshold = t,
        Accuracy = round(m["Accuracy"], 3), Sensitivity = round(m["Sensitivity"], 3),
        Specificity = round(m["Specificity"], 3), Precision = round(m["Precision"], 3),
        F1 = round(m["F1"], 3), row.names = NULL
      ))
    }
  }
  cat("Note: threshold table is descriptive on the single test split only and is NOT used to select a cutoff. With class imbalance, 0.5 accuracy is dominated by the majority class.\n")
  print(threshold_results[threshold_results$Method == "Logistic extended", ], row.names = FALSE)

  if (!is.null(solo_prob) && nrow(solo_test) > 0) {
    solo_auc <- compute_auc(compute_roc(solo_test$Y, solo_prob))
  }

  coef_ext <- coef(logit_ext)
  na_ci <- matrix(NA_real_, nrow = length(coef_ext), ncol = 2,
                  dimnames = list(names(coef_ext), c("2.5 %", "97.5 %")))
  ci_ext <- tryCatch(
    as.matrix(exp(suppressWarnings(confint(logit_ext)))),
    error = function(e) {
      cat("Note: could not compute confint(logit_ext) (", conditionMessage(e),
          "); confidence limits set to NA.\n", sep = "")
      na_ci
    }
  )
  if (nrow(ci_ext) != length(coef_ext) || ncol(ci_ext) < 2) {
    ci_ext <- na_ci
  } else if (!is.null(rownames(ci_ext)) && all(names(coef_ext) %in% rownames(ci_ext))) {
    ci_ext <- ci_ext[match(names(coef_ext), rownames(ci_ext)), , drop = FALSE]
  }
  or_table <- data.frame(
    term = names(coef_ext),
    odds_ratio = exp(coef_ext),
    ci_low = as.numeric(ci_ext[, 1]),
    ci_high = as.numeric(ci_ext[, 2]),
    row.names = NULL
  )

  # Pick the main structural, shock, and style terms so the forest plot stays readable.
  # Factor signs/order are arbitrary and depend on factor-analysis loadings, so plot
  # labels use neutral dimension names rather than asserting directions.
  key_terms <- c("howmany2", "howmany3", "howmany4+", "age35 - 44 years", "age65 and older",
                 "negative_shock", "logistical_shock", "current_alcohol", "factor1", "factor2")
  key_labels <- c(
    "Shared account: 2 users", "Shared account: 3 users", "Shared account: 4+ users",
    "Age: 35-44 vs 18-24", "Age: 65+ vs 18-24",
    "Negative shock", "Logistical shock", "Regular alcohol",
    "Factor 1 (price dimension)", "Factor 2 (basket-size/variety dimension)"
  )
  keep_idx <- key_terms %in% or_table$term
  present_terms <- key_terms[keep_idx]
  present_labels <- key_labels[keep_idx]

  if (length(present_terms) == 0) {
    cat("No key terms found in the extended model; skipping odds-ratio plot and table.\n")
  } else {
    or_plot_df <- or_table[or_table$term %in% present_terms, ]
    or_plot_df$Label <- factor(or_plot_df$term, levels = rev(present_terms),
                               labels = rev(present_labels))

    p_or <- ggplot(or_plot_df, aes(x = Label, y = odds_ratio)) +
      geom_hline(yintercept = 1, linetype = "dashed", color = "grey50") +
      geom_errorbar(aes(ymin = ci_low, ymax = ci_high), width = 0.2,
                    color = "#4C78A8", linewidth = 0.8) +
      geom_point(size = 3, color = "#4C78A8") +
      coord_flip() +
      labs(
        title = "Key Odds Ratios in Extended Logistic Regression (95% CI)",
        subtitle = "Observational odds ratios from the extended logistic model (associations, not causal effects)",
        x = NULL,
        y = "Odds ratio (exp(beta))"
      ) +
      theme_minimal()
    print(p_or)

    key_or_print <- or_plot_df[, c("Label", "odds_ratio", "ci_low", "ci_high")]
    key_or_print[, 2:4] <- round(key_or_print[, 2:4], 3)
    print(key_or_print, row.names = FALSE)
  }
  cat("Solo-account Extended AUC:", round(solo_auc, 3), "\n")

  write_output_csv(results, paste0("classification_results_", year, ".csv"), row.names = FALSE)
  write_output_csv(threshold_results, paste0("classification_thresholds_", year, ".csv"), row.names = FALSE)
  write_output_csv(data.frame(term = names(coef(logit_base)), odds_ratio = exp(coef(logit_base))),
                   paste0("logit_baseline_or_", year, ".csv"), row.names = FALSE)
  write_output_csv(or_table, paste0("logit_extended_or_", year, ".csv"), row.names = FALSE)

  list(dat = dat, train_dat = train_dat, test_dat = test_dat,
       logit_base = logit_base, logit_ext = logit_ext,
       logit_ext_solo = logit_ext_solo, prob_base = prob_base, prob_ext = prob_ext,
       solo_prob = solo_prob, solo_test = solo_test, solo_auc = solo_auc,
       results = results, threshold_results = threshold_results,
       or_table = or_table, compute_roc = compute_roc, compute_auc = compute_auc)
}

# ------------------------------------------------------------------------------
# Stage 5 — spend-per-order OLS regressions (full sample and solo account)
# ------------------------------------------------------------------------------
stage_regression <- function(year, customers, features) {
  year <- normalise_year(year)

  if (!(year_attr_matches(customers, year) && year_attr_matches(features, year) &&
        nrow(customers) > 0 && nrow(features) > 0 &&
        setequal(customers[["Survey ResponseID"]], features$customer_id))) {
    stop("Could not build aligned `features` and `customers` for year ", year,
         ". Run stage 2 and check its output.", call. = FALSE)
  }

  required_customer_cols <- c(
    "Survey ResponseID", "underestimator", "n_orders", "Q-demos-income",
    "Q-amazon-use-hh-size", "Q-amazon-use-howmany", "Q-amazon-use-how-oft",
    "negative_shock", "logistical_shock", "solo_account", "solo_household"
  )
  missing_customer_cols <- setdiff(required_customer_cols, names(customers))
  missing_feature_cols <- setdiff(c("customer_id", "avg_spend_per_order"), names(features))
  if (length(missing_customer_cols) > 0) {
    stop("Stage 5: customers table is missing required column(s): ",
         paste(missing_customer_cols, collapse = ", "))
  }
  if (length(missing_feature_cols) > 0) {
    stop("Stage 5: features table is missing required column(s): ",
         paste(missing_feature_cols, collapse = ", "))
  }

  spend_col <- features[, c("customer_id", "avg_spend_per_order")]
  names(spend_col)[1] <- "Survey ResponseID"
  reg_merged <- merge(customers, spend_col, by = "Survey ResponseID",
                      all.x = TRUE, sort = FALSE)

  # solo_account / solo_household are derived from two columns that are already
  # covariates below, so listing them here makes the complete-case rule explicit
  # without dropping any extra customers.
  reg_vars <- c(
    "avg_spend_per_order", "underestimator", "Q-demos-income",
    "Q-amazon-use-hh-size", "Q-amazon-use-howmany", "Q-amazon-use-how-oft",
    "negative_shock", "logistical_shock", "solo_account", "solo_household"
  )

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

  # Build the shock interaction columns explicitly with transform(), just like in the Iris lab.
  dat <- transform(
    dat,
    underest_neg = underestimator * negative_shock,
    underest_logist = underestimator * logistical_shock
  )

  # Plot group means first so we can see the spend gap before fitting the regressions.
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
    data.frame(Sample = full_label, Underestimator = dat$underestimator,
               Spend = dat$avg_spend_per_order),
    data.frame(Sample = solo_label, Underestimator = solo_dat$underestimator,
               Spend = solo_dat$avg_spend_per_order)
  )
  plot_groups$Sample <- factor(plot_groups$Sample, levels = c(full_label, solo_label))

  # sd() is NA for a single observation, so return NA instead of a misleading SE.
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

  # Drop single-level factors only for degenerate samples; on the real data all
  # terms remain in the model unchanged.
  lm_formula <- function(response, terms, data) {
    keep <- vapply(terms, function(tm) {
      vals <- data[[tm]]
      if (is.null(vals)) return(FALSE)
      if (is.factor(vals) || is.character(vals)) {
        return(length(unique(vals[!is.na(vals)])) >= 2)
      }
      TRUE
    }, logical(1))
    reformulate(terms[keep], response = response)
  }

  focal_terms <- c("underestimator", "negative_shock", "logistical_shock",
                   "underest_neg", "underest_logist")
  full_formula <- lm_formula(
    "avg_spend_per_order",
    c(focal_terms, "income", "hh_size", "howmany", "how_oft"),
    dat
  )

  # In solo_dat, howmany is always "1 (just me!)" so we leave it out of the formula.
  solo_formula <- lm_formula(
    "avg_spend_per_order",
    c(focal_terms, "income", "hh_size", "how_oft"),
    solo_dat
  )

  fit_full <- lm(full_formula, data = dat)
  fit_solo <- lm(solo_formula, data = solo_dat)

  cat("Spend per order distribution (Full):\n")
  print(round(summary(dat$avg_spend_per_order), 2))
  cat("Full sample adj R2:", round(summary(fit_full)$adj.r.squared, 4),
      "| Solo account adj R2:", round(summary(fit_solo)$adj.r.squared, 4), "\n")

  # Counts for the shock interaction cells. The solo-household (single-person
  # household) model is intentionally out of scope: it is a proposal extension
  # that was not implemented, and this is a small interaction cell
  # (negative-shock underestimators in solo-account + solo-household), not a
  # modelling sample.
  cat("Shocked underestimators - Full:",
      sum(dat$underestimator == 1 & dat$negative_shock == 1, na.rm = TRUE),
      "| Small interaction cell (negative shock, underestimator, solo account + solo household):",
      sum(dat$underestimator == 1 & dat$negative_shock == 1 &
            dat$solo_account == 1 & dat$solo_household == 1, na.rm = TRUE), "\n")

  # Descriptive (unadjusted) annual spend and revenue concentration.
  dat$total_spend <- dat$n_orders * dat$avg_spend_per_order
  solo_dat$total_spend <- solo_dat$n_orders * solo_dat$avg_spend_per_order
  u_full <- dat$underestimator == 1
  u_solo <- solo_dat$underestimator == 1

  # Guard every ratio: both groups must be non-empty and the denominator positive.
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
    focal <- c("underestimator", "negative_shock", "logistical_shock",
               "underest_neg", "underest_logist")
    ci <- tryCatch(
      confint(fit),
      error = function(e) {
        tryCatch(
          confint.default(fit),
          error = function(e2) {
            matrix(NA_real_, nrow = length(coef(fit)), ncol = 2,
                   dimnames = list(names(coef(fit)), c("2.5 %", "97.5 %")))
          }
        )
      }
    )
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
    # Only draw error bars where a standard error could be computed.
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

  write_output_csv(coef_summary, paste0("regression_coefs_", year, ".csv"), row.names = FALSE)

  list(fit_full = fit_full, fit_solo = fit_solo, coef_summary = coef_summary,
       spend_df = spend_df, dat = dat, solo_dat = solo_dat)
}

# ------------------------------------------------------------------------------
# Stage 6 — descriptive 2021 vs 2022 order-rate/prevalence check
# ------------------------------------------------------------------------------
stage_robustness <- function(d2021, raw) {
  # Validate the 2021 customer table.
  if (!is.data.frame(d2021) || nrow(d2021) == 0 ||
      !year_attr_matches(d2021, 2021L)) {
    stop("Stage 6 requires the 2021 customer table with a 2021 year attribute.")
  }

  # Build 2022 using the same raw data; this writes amazon_2022.csv and
  # customers_2022.csv as intentional side effects, while the 2021 objects are
  # kept untouched in the calling environment.
  d2022 <- NULL
  robustness_error <- NULL
  d2022 <- tryCatch(
    local({
      cand <- stage_build_dataset(2022L, raw)$customers
      if (!is.data.frame(cand) || nrow(cand) == 0) stop("2022 build returned no customers")
      if (!year_attr_matches(cand, 2022L)) {
        stop("2022 build returned data without a valid 2022 year attribute; ",
             "check the year handling in stage 1")
      }
      cand
    }),
    error = function(e) {
      robustness_error <<- conditionMessage(e)
      message("2022 robustness check could not be completed: ", robustness_error)
      NULL
    }
  )

  if (is.null(d2022)) {
    stop("2022 robustness check failed: ", robustness_error, call. = FALSE)
  }

  # NA-safe helpers: a percentage is NA (not NaN) when the denominator is empty.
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
      robust_table$UnderestimatorPct[1],
      robust_table$SoloAccountUnderestPct[1],
      robust_table$SoloHouseholdUnderestPct[1],
      robust_table$UnderestimatorPct[2],
      robust_table$SoloAccountUnderestPct[2],
      robust_table$SoloHouseholdUnderestPct[2]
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
    same_status <- sum(both_years$underestimator_2021[both_def] ==
                         both_years$underestimator_2022[both_def])
    cat(sprintf("Defined in both years: %d | Same status: %d (%.1f%%)\n",
                n_both_def, same_status, 100 * same_status / n_both_def))

    def_tab <- table(
      factor(both_years$underestimator_2021[both_def], levels = c(0, 1)),
      factor(both_years$underestimator_2022[both_def], levels = c(0, 1))
    )
    po <- sum(diag(def_tab)) / n_both_def
    pe <- sum(rowSums(def_tab) * colSums(def_tab)) / n_both_def^2
    kappa <- if (is.na(pe) || pe >= 1) NA_real_ else (po - pe) / (1 - pe)
    cat(sprintf("Agreement beyond chance (Cohen's kappa, defined 2x2 table): %s\n",
                ifelse(is.na(kappa), "NA (no variation to compare)", round(kappa, 3))))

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

  write_output_csv(robust_table, "robustness_2022.csv", row.names = FALSE)

  if (nrow(both_years) == 0) {
    trans_df <- data.frame(Year2021 = character(0), Year2022 = character(0),
                           Count = integer(0), stringsAsFactors = FALSE)
  } else {
    trans_df <- as.data.frame(trans_tab, stringsAsFactors = FALSE)
    names(trans_df) <- c("Year2021", "Year2022", "Count")
    trans_df$Year2021 <- ifelse(is.na(trans_df$Year2021), "Undefined (NA)",
                                as.character(trans_df$Year2021))
    trans_df$Year2022 <- ifelse(is.na(trans_df$Year2022), "Undefined (NA)",
                                as.character(trans_df$Year2022))
  }
  write_output_csv(trans_df, "robustness_transitions_2022.csv", row.names = FALSE)

  list(robust_table = robust_table, both_years = both_years,
       trans_tab = trans_tab, trans_df = trans_df)
}

# ------------------------------------------------------------------------------
# Main entry point
# ------------------------------------------------------------------------------
main <- function() {
  args <- commandArgs(trailingOnly = TRUE)

  # Optional full-history merge subcommand; exit before loading analysis packages.
  if (length(args) >= 1 && identical(args[1], "merge")) {
    purchases_path <- if (length(args) >= 2) args[2] else "amazon-purchases.csv"
    survey_path <- if (length(args) >= 3) args[3] else "survey.csv"
    output_path <- if (length(args) >= 4) args[4] else "amazon_merged.csv"
    merge_full_history(purchases_path, survey_path, output_path)
    return(invisible(NULL))
  }

  suppressPackageStartupMessages({
    library(ggplot2)
    library(cluster)
  })

  # Analysis year: CLI argument wins; otherwise respect an existing valid `year`
  # in the session (default 2021).
  analysis_year <- 2021L
  if (length(args) >= 1) {
    parsed_year <- suppressWarnings(as.numeric(args[1]))
    if (!is_valid_year(parsed_year)) {
      stop("Invalid year argument '", args[1],
           "': expected a single whole integer year (e.g. 2021 or 2022)")
    }
    analysis_year <- as.integer(parsed_year)
  } else if (exists("year", envir = globalenv(), inherits = FALSE)) {
    existing_year <- get("year", envir = globalenv(), inherits = FALSE)
    if (is_valid_year(existing_year)) {
      analysis_year <- as.integer(existing_year)
    }
  }
  analysis_year <- as.integer(analysis_year)

  raw <- load_raw_inputs()

  # Stage 1
  s1 <- stage_build_dataset(analysis_year, raw)
  # Stage 2
  s2 <- stage_features(analysis_year, s1$merged, s1$customers)
  # Stage 3
  s3 <- stage_clustering(analysis_year, s1$customers, s2$features)
  # Stage 4
  s4 <- stage_classification(analysis_year, s1$customers, s2$features)
  # Stage 5
  s5 <- stage_regression(analysis_year, s1$customers, s2$features)
  # Stage 6 only applies to the 2021 base with the 2022 descriptive comparison.
  if (analysis_year == 2021L) {
    s6 <- stage_robustness(s1$customers, raw)
  } else {
    s6 <- NULL
    message("Skipping stage 6 (2022 descriptive check) because analysis year is ",
            analysis_year, "; it requires 2021 as the base year.")
  }

  invisible(list(
    year = analysis_year,
    stage1 = s1,
    stage2 = s2,
    stage3 = s3,
    stage4 = s4,
    stage5 = s5,
    stage6 = s6
  ))
}

# Entry point: RStudio users set RUN_FULL_MERGE_ONLY <- TRUE at the top of this
# file to run only the full-history merge; otherwise main() runs the analysis
# (or the terminal `merge` subcommand).
if (isTRUE(RUN_FULL_MERGE_ONLY)) {
  merge_full_history()
} else {
  if (interactive()) {
    message("Note: Source / Run All runs the main analysis only. ",
            "For the full-history merge (amazon_merged.csv), set ",
            "RUN_FULL_MERGE_ONLY <- TRUE at the top and Source again, ",
            "or run `Rscript amazon_analysis.R merge` in a terminal.")
  }
  main()
}
