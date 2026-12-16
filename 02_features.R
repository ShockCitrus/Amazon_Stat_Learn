#!/usr/bin/env Rscript
# Part I (proposal, confirmatory) — Stage 02: per-order features and factor
# analysis.
#
# The proposal warns against using total annual spend or total categories as
# features because they grow mechanically with the number of orders and would
# leak order volume. We therefore build per-order / per-item intensity features:
#
#   avg_spend_per_order   mean spend (price * quantity) per order
#   items_per_order       mean number of item rows per order
#   categories_per_order  mean number of distinct categories per order
#   avg_item_price        mean item price (per item row)
#   sd_item_price         standard deviation of item price
#   pct_cheap_items       share of item rows priced under $15
#
# An order is one distinct Order Date for a customer (same definition as stage
# 01). We then run a maximum-likelihood factor analysis on the standardised
# features (as in the course wine lab) to get interpretable buying-style scores.
#
# Usage:
#   Rscript 02_features.R [year] [items.csv] [customers.csv] [orders.csv] [features.csv]
#
# Defaults: 2021, amazon_<year>.csv, customers_<year>.csv, orders_<year>.csv,
#           features_<year>.csv
#
# R scope note: base R + dplyr verbs seen in the course labs; `as.Date`,
# `match`, `write.csv`, `sprintf` and `unclass` (extract factor loadings) are
# necessary I/O/lookup/helper constructs outside the lab code.

suppressPackageStartupMessages(library(dplyr))

args <- commandArgs(trailingOnly = TRUE)
year           <- if (length(args) >= 1) as.integer(args[1]) else 2021L
items_path     <- if (length(args) >= 2) args[2] else sprintf("amazon_%d.csv", year)
customers_path <- if (length(args) >= 3) args[3] else sprintf("customers_%d.csv", year)
orders_path    <- if (length(args) >= 4) args[4] else sprintf("orders_%d.csv", year)
features_path  <- if (length(args) >= 5) args[5] else sprintf("features_%d.csv", year)

if (is.na(year)) stop("year must be a 4-digit calendar year, e.g. 2021")
if (!file.exists(items_path)) stop(paste(items_path, "was not found (run 01_build_dataset.R first)"))

# Read item-level rows with base read.csv (fread corrupts quoted titles; see
# docs/decisions.md D004). Only the five transaction columns are used.
items <- read.csv(items_path, check.names = FALSE, stringsAsFactors = FALSE)
items$price <- as.numeric(items[["Purchase Price Per Unit"]])
items$quantity <- as.numeric(items$Quantity)
items$order_date <- as.Date(items[["Order Date"]])
items$item_total <- items$price * items$quantity
items$cheap <- items$price < 15
items$category_clean <- ifelse(items$Category == "", NA_character_, items$Category)
names(items)[names(items) == "Survey ResponseID"] <- "customer_id"

if (any(is.na(items$price)) || any(is.na(items$quantity)) || any(is.na(items$order_date))) {
  stop("unparseable price, quantity or order date in item rows")
}

# Per-order table: group item rows by customer and Order Date.
orders <- items %>%
  group_by(customer_id, order_date) %>%
  summarise(
    n_item_rows = sum(!is.na(price)),
    n_units = sum(quantity, na.rm = TRUE),
    order_spend = sum(item_total, na.rm = TRUE),
    n_categories = length(unique(category_clean[!is.na(category_clean)])),
    mean_item_price = mean(price, na.rm = TRUE),
    pct_cheap = mean(cheap, na.rm = TRUE)
  )
orders <- as.data.frame(orders)
orders <- orders[order(orders$customer_id, orders$order_date), ]
write.csv(orders, orders_path, row.names = FALSE)

# Customer-level features from orders and from item rows.
order_features <- orders %>%
  group_by(customer_id) %>%
  summarise(
    n_orders_order_table = sum(!is.na(order_spend)),
    avg_spend_per_order = mean(order_spend, na.rm = TRUE),
    items_per_order = mean(n_item_rows, na.rm = TRUE),
    categories_per_order = mean(n_categories, na.rm = TRUE)
  ) %>%
  as.data.frame()

item_features <- items %>%
  group_by(customer_id) %>%
  summarise(
    avg_item_price = mean(price, na.rm = TRUE),
    sd_item_price = sd(price, na.rm = TRUE),
    pct_cheap_items = mean(cheap, na.rm = TRUE),
    n_item_rows_total = sum(!is.na(price))
  ) %>%
  as.data.frame()

# Base-R lookup by customer id (match outside lab scope, needed to avoid a join).
idx <- match(order_features$customer_id, item_features$customer_id)
order_features$avg_item_price <- item_features$avg_item_price[idx]
order_features$sd_item_price <- item_features$sd_item_price[idx]
order_features$pct_cheap_items <- item_features$pct_cheap_items[idx]
order_features$n_item_rows_total <- item_features$n_item_rows_total[idx]

feature_vars <- c("avg_spend_per_order", "items_per_order",
                  "categories_per_order", "avg_item_price",
                  "sd_item_price", "pct_cheap_items")

cat(sprintf("year                  : %d\n", year))
cat(sprintf("orders                : %s\n", format(nrow(orders), big.mark = ",")))
cat(sprintf("customers             : %s\n", format(nrow(order_features), big.mark = ",")))
complete_row <- rep(TRUE, nrow(order_features))
for (v in feature_vars) complete_row <- complete_row & !is.na(order_features[[v]])
cat(sprintf("missing features      : %s customers with any NA\n", sum(!complete_row)))

# Complete rows for the factor analysis (sd is NA for one-item customers).
features_complete <- order_features[complete_row, , drop = FALSE]
X <- scale(as.matrix(features_complete[, feature_vars]))
cat(sprintf("complete for FA       : %s\n", format(nrow(X), big.mark = ",")))
cat("\nCorrelation matrix of features:\n")
print(round(cor(X), 2))

# Number of factors: run 2 and 3 factors (course lab uses 3) and inspect.
fa2 <- factanal(X, factors = 2, rotation = "varimax", scores = "regression")
fa3 <- factanal(X, factors = 3, rotation = "varimax", scores = "regression")

cat("\nFactor analysis: 2 factors (varimax)\n")
print(fa2)
print(fa2$loadings, cutoff = 0.40)
cat("\nFactor analysis: 2 factors (none)\n")
print(factanal(X, factors = 2, rotation = "none")$loadings, cutoff = 0.40)
cat("\nFactor analysis: 3 factors (varimax)\n")
print(fa3)
print(fa3$loadings, cutoff = 0.40)

# Save loadings and variance explained for the report (small derived summaries).
variance_explained <- function(fit) colSums(fit$loadings[, , drop = FALSE]^2) / ncol(X)
var2 <- variance_explained(fa2)
var3 <- variance_explained(fa3)
fa_summary <- data.frame(
  solution = c(rep("2 factors", length(var2)), rep("3 factors", length(var3))),
  factor = c(paste0("Factor", seq_along(var2)), paste0("Factor", seq_along(var3))),
  variance_explained = c(var2, var3)
)
fa_summary$cumulative <- c(cumsum(var2), cumsum(var3))
write.csv(fa_summary, sprintf("fa_summary_%d.csv", year), row.names = FALSE)
cat("\nVariance explained by solution:\n")
print(fa_summary)

# Chosen solution: 2 factors (clean price-level vs basket-size/variety split;
# 3 factors adds a weak third factor with little variance explained).
K_FACTORS <- 2
fa_fit <- if (K_FACTORS == 2) fa2 else fa3
scores <- as.data.frame(fa_fit$scores)
names(scores) <- paste0("factor", seq_len(K_FACTORS))
scores$customer_id <- features_complete$customer_id

# Attach scores back to the full feature table (NA for incomplete rows).
features <- order_features
score_idx <- match(features$customer_id, scores$customer_id)
for (k in seq_len(K_FACTORS)) {
  features[[paste0("factor", k)]] <- scores[[paste0("factor", k)]][score_idx]
}
write.csv(features, features_path, row.names = FALSE)

loadings_out <- as.data.frame(unclass(fa_fit$loadings))
loadings_out$feature <- rownames(loadings_out)
write.csv(loadings_out, sprintf("fa_loadings_%d.csv", year), row.names = FALSE)

cat(sprintf("\noutput orders         : %s (%d rows)\n", orders_path, nrow(orders)))
cat(sprintf("output features       : %s (%d rows, %d columns)\n",
            features_path, nrow(features), ncol(features)))
cat("\nFactor loadings (chosen solution):\n")
print(round(fa_fit$loadings, 3))
cat("\nFactor scores summary:\n")
print(summary(scores[, paste0("factor", seq_len(K_FACTORS)), drop = FALSE]))
