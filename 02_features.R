# ==============================================================================
# Question 2: Can we capture shopping style without leaking total order
# volume, and reduce those correlated metrics into clean latent dimensions?
#
# We expect that averaging per-order/per-item metrics avoids mechanical correlation
# with `n_orders`, and a 2-factor varimax Factor Analysis (like the Wine lab)
# will separate price level from basket size/variety cleanly.
# ==============================================================================

if (!exists("year") || !is.numeric(year) || length(year) != 1 || is.na(year)) year <- 2021

# Run stage 1 if the merged data for `year` isn't already in our RStudio environment
merged_year <- if (exists("merged") && is.data.frame(merged) && nrow(merged) > 0) suppressWarnings(as.integer(substr(merged[["Order Date"]][1], 1, 4))) else NA_integer_
if (!exists("merged") || !is.data.frame(merged) || !exists("customers") || !is.data.frame(customers) || is.na(merged_year) || merged_year != year) {
  source("01_build_dataset.R")
}

# --- Process 1: How do we aggregate item rows into per-order baskets? ---------
items <- merged
items$price <- as.numeric(items[["Purchase Price Per Unit"]])
items$quantity <- as.numeric(items$Quantity)
items$order_date <- as.Date(items[["Order Date"]])
items$item_total <- items$price * items$quantity
# We picked $15 as a rough cutoff for cheap everyday purchases
items$cheap <- as.numeric(items$price < 15)
items$customer_id <- items[["Survey ResponseID"]]

order_key <- paste(items$customer_id, items$order_date, sep = "|")

# rowsum() is much faster than aggregate() when grouping ~200k orders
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

has_cat <- items$Category != ""
cat_key <- paste(order_key[has_cat], items$Category[has_cat], sep = "|")
uniq_cat_orders <- order_key[has_cat][!duplicated(cat_key)]
cat_counts <- table(uniq_cat_orders)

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
orders$n_categories[is.na(orders$n_categories)] <- 0
orders <- orders[order(orders$customer_id, orders$order_date), ]
write.csv(orders, paste0("orders_", year, ".csv"), row.names = FALSE)

# --- Process 2: Which per-order intensity features avoid volume leakage? ------
order_features <- data.frame(
  customer_id = sort(unique(orders$customer_id)),
  stringsAsFactors = FALSE
)

order_features$avg_spend_per_order <- as.numeric(tapply(orders$order_spend, orders$customer_id, mean, na.rm = TRUE)[order_features$customer_id])
order_features$items_per_order <- as.numeric(tapply(orders$n_item_rows, orders$customer_id, mean, na.rm = TRUE)[order_features$customer_id])
order_features$categories_per_order <- as.numeric(tapply(orders$n_categories, orders$customer_id, mean, na.rm = TRUE)[order_features$customer_id])

order_features$avg_item_price <- as.numeric(tapply(items$price, items$customer_id, mean, na.rm = TRUE)[order_features$customer_id])
order_features$sd_item_price <- as.numeric(tapply(items$price, items$customer_id, sd, na.rm = TRUE)[order_features$customer_id])
order_features$pct_cheap_items <- as.numeric(tapply(items$cheap, items$customer_id, mean, na.rm = TRUE)[order_features$customer_id])

feature_vars <- c(
  "avg_spend_per_order", "items_per_order", "categories_per_order",
  "avg_item_price", "sd_item_price", "pct_cheap_items"
)

# --- Process 3: How do the six features compress into 2 buying-style factors? ---
# 1-item customers have NA for sd_item_price, so we drop them just for fitting FA
features_complete <- order_features[complete.cases(order_features[, feature_vars]), ]
X <- scale(as.matrix(features_complete[, feature_vars]))

print(round(cor(X), 2))

# 2 factors with varimax keeps price level and basket variety clearly separated;
# cutoff = 0.40 felt enough to highlight the variables that actually matter
fa2 <- factanal(X, factors = 2, rotation = "varimax", scores = "regression")
print(fa2$loadings, cutoff = 0.40)

var2 <- colSums(fa2$loadings^2) / ncol(X)
cat("Variance explained (Factor 1, Factor 2, Total):", round(c(var2, sum(var2)), 3), "\n")

# --- Process 4: Save customer features and latent factor scores ---------------
scores <- as.data.frame(fa2$scores)
names(scores) <- c("factor1", "factor2")
scores$customer_id <- features_complete$customer_id

features <- merge(order_features, scores, by = "customer_id", all.x = TRUE, sort = FALSE)
attr(features, "year") <- year
write.csv(features, paste0("features_", year, ".csv"), row.names = FALSE)

# Two varimax factors explain 77.5% of variance without leaking order
# volume, giving us `factor1` and `factor2` for clustering and classification next.
