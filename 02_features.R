# ==============================================================================
# Question 2: Can we capture shopping style without leaking total order
# volume, and reduce those correlated metrics into clean latent dimensions?
#
# We expect that averaging per-order/per-item metrics avoids mechanical correlation
# with `n_orders`, and a 2-factor varimax Factor Analysis (like the Wine lab)
# will separate price level from basket size/variety cleanly.
# ==============================================================================

if (!exists("year") || !is.numeric(year) || length(year) != 1 || is.na(year)) year <- 2021
year <- as.integer(year)

# Run stage 1 if the merged data for `year` isn't already in our RStudio environment
merged_valid <- exists("merged", inherits = FALSE) &&
  is.data.frame(merged) && nrow(merged) > 0 &&
  all(c("Survey ResponseID", "Order Date") %in% names(merged))
merged_year <- NA_integer_
if (merged_valid) {
  merged_attr <- attr(merged, "year")
  if (!is.null(merged_attr)) {
    merged_year <- suppressWarnings(as.integer(merged_attr))
  } else {
    # Older cached objects have no year attribute; fall back to first Order Date
    merged_year <- suppressWarnings(as.integer(substr(merged[["Order Date"]][1], 1, 4)))
  }
}

customers_valid <- exists("customers", inherits = FALSE) &&
  is.data.frame(customers) &&
  "Survey ResponseID" %in% names(customers) &&
  !is.null(attr(customers, "year")) &&
  identical(suppressWarnings(as.integer(attr(customers, "year"))), year)

ids_align <- merged_valid && customers_valid &&
  setequal(unique(merged[["Survey ResponseID"]]), customers[["Survey ResponseID"]])

if (!merged_valid || is.na(merged_year) || merged_year != year || !customers_valid || !ids_align) {
  source("01_build_dataset.R")
}

# Stop clearly if stage 1 still did not produce valid, matching objects
if (!exists("merged", inherits = FALSE) || !is.data.frame(merged) || nrow(merged) == 0 ||
    !all(c("Survey ResponseID", "Order Date") %in% names(merged)) ||
    is.null(attr(merged, "year")) ||
    !identical(suppressWarnings(as.integer(attr(merged, "year"))), year)) {
  stop("Stage 1 (01_build_dataset.R) did not produce a valid `merged` table for year ", year)
}
if (!exists("customers", inherits = FALSE) || !is.data.frame(customers) ||
    !"Survey ResponseID" %in% names(customers) ||
    is.null(attr(customers, "year")) ||
    !identical(suppressWarnings(as.integer(attr(customers, "year"))), year)) {
  stop("Stage 1 (01_build_dataset.R) did not produce a valid `customers` table for year ", year)
}
if (!setequal(unique(merged[["Survey ResponseID"]]), customers[["Survey ResponseID"]])) {
  stop("Customer IDs in `merged` and `customers` do not align for year ", year)
}

# --- Process 1: How do we aggregate item rows into per-order baskets? ---------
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
# Unit convention: the proposal defines item counts/price stats per item row,
# while order_spend = price * quantity; `mean_item_price` in `orders` is
# therefore the average unit price per item row, not total spend per row.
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
write.csv(orders, paste0("orders_", year, ".csv"), row.names = FALSE)

# --- Process 2: Which per-order intensity features avoid volume leakage? ------
order_features <- data.frame(
  customer_id = sort(unique(orders$customer_id)),
  stringsAsFactors = FALSE
)

order_features$avg_spend_per_order <- as.numeric(tapply(orders$order_spend, orders$customer_id, mean, na.rm = TRUE)[order_features$customer_id])
order_features$items_per_order <- as.numeric(tapply(orders$n_item_rows, orders$customer_id, mean, na.rm = TRUE)[order_features$customer_id])
order_features$categories_per_order <- as.numeric(tapply(orders$n_categories, orders$customer_id, mean, na.rm = TRUE)[order_features$customer_id])
order_features$categories_per_order[is.nan(order_features$categories_per_order)] <- NA_real_

order_features$avg_item_price <- as.numeric(tapply(items$price, items$customer_id, mean, na.rm = TRUE)[order_features$customer_id])
# SD is undefined for 1-item customers, so sd_item_price stays NA for them
order_features$sd_item_price <- as.numeric(tapply(items$price, items$customer_id, sd, na.rm = TRUE)[order_features$customer_id])
order_features$pct_cheap_items <- as.numeric(tapply(items$cheap, items$customer_id, mean, na.rm = TRUE)[order_features$customer_id])

feature_vars <- c(
  "avg_spend_per_order", "items_per_order", "categories_per_order",
  "avg_item_price", "sd_item_price", "pct_cheap_items"
)

# --- Process 3: How do the six features compress into 2 buying-style factors? ---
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
# cutoff = 0.40 felt enough to highlight the variables that actually matter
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

# --- Process 4: Save customer features and latent factor scores ---------------
scores <- as.data.frame(fa2$scores)
names(scores) <- c("factor1", "factor2")
scores$customer_id <- features_complete$customer_id

features <- merge(order_features, scores, by = "customer_id", all.x = TRUE, sort = FALSE)
attr(features, "year") <- year
write.csv(features, paste0("features_", year, ".csv"), row.names = FALSE)

# The two varimax factors summarize buying style without leaking order volume;
# they are used in classification (04_classification.R), while clustering
# (03_clustering.R) uses the six raw per-order features.
