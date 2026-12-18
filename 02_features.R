# ==============================================================================
# 02_features.R
# Internal Question 2: Can we capture shopping style without leaking total order
# volume, and reduce those correlated metrics into clean latent dimensions?
#
# Hypothesis: Averaging per-order/per-item metrics (spend, items, categories,
# price, SD, % cheap items) avoids mechanical correlation with `n_orders`, and
# a 2-factor varimax Factor Analysis (like the Wine lab) will separate price
# level from basket size/variety cleanly.
# ==============================================================================

library(ggplot2)

# --- Settings -----------------------------------------------------------------
year <- 2021
items_path <- paste0("amazon_", year, ".csv")
orders_path <- paste0("orders_", year, ".csv")
features_path <- paste0("features_", year, ".csv")

# --- Process 1: How do we aggregate item rows into per-order baskets? ---------
items <- read.csv(items_path, check.names = FALSE, stringsAsFactors = FALSE)
items$price <- as.numeric(items[["Purchase Price Per Unit"]])
items$quantity <- as.numeric(items$Quantity)
items$order_date <- as.Date(items[["Order Date"]])
items$item_total <- items$price * items$quantity
items$cheap <- as.numeric(items$price < 15)
items$customer_id <- items[["Survey ResponseID"]]

order_key <- paste(items$customer_id, items$order_date, sep = "|")

# rowsum() sums numeric columns by order group quickly in base R
order_sums <- rowsum(
  cbind(
    n_item_rows = 1,
    n_units = items$quantity,
    price_sum = items$price,
    order_spend = items$item_total,
    cheap_sum = items$cheap
  ),
  group = order_key,
  reorder = FALSE
)

has_cat <- items$Category != ""
cat_key <- paste(order_key[has_cat], items$Category[has_cat], sep = "|")
uniq_cat_orders <- order_key[has_cat][!duplicated(cat_key)]
cat_counts <- table(uniq_cat_orders)

first_idx <- !duplicated(order_key)
orders <- data.frame(
  customer_id = items$customer_id[first_idx],
  order_date = items$order_date[first_idx],
  n_item_rows = order_sums[, "n_item_rows"],
  n_units = order_sums[, "n_units"],
  order_spend = order_sums[, "order_spend"],
  n_categories = as.numeric(cat_counts[order_key[first_idx]]),
  mean_item_price = order_sums[, "price_sum"] / order_sums[, "n_item_rows"],
  pct_cheap = order_sums[, "cheap_sum"] / order_sums[, "n_item_rows"],
  stringsAsFactors = FALSE
)
orders$n_categories[is.na(orders$n_categories)] <- 0
orders <- orders[order(orders$customer_id, orders$order_date), ]
write.csv(orders, orders_path, row.names = FALSE)

# --- Process 2: Which per-order intensity features avoid volume leakage? ------
order_features <- data.frame(
  customer_id = sort(unique(orders$customer_id)),
  stringsAsFactors = FALSE
)

order_features$n_orders_order_table <- as.numeric(table(orders$customer_id)[order_features$customer_id])
order_features$avg_spend_per_order <- as.numeric(tapply(orders$order_spend, orders$customer_id, mean, na.rm = TRUE)[order_features$customer_id])
order_features$items_per_order <- as.numeric(tapply(orders$n_item_rows, orders$customer_id, mean, na.rm = TRUE)[order_features$customer_id])
order_features$categories_per_order <- as.numeric(tapply(orders$n_categories, orders$customer_id, mean, na.rm = TRUE)[order_features$customer_id])

order_features$avg_item_price <- as.numeric(tapply(items$price, items$customer_id, mean, na.rm = TRUE)[order_features$customer_id])
order_features$sd_item_price <- as.numeric(tapply(items$price, items$customer_id, sd, na.rm = TRUE)[order_features$customer_id])
order_features$pct_cheap_items <- as.numeric(tapply(items$cheap, items$customer_id, mean, na.rm = TRUE)[order_features$customer_id])
order_features$n_item_rows_total <- as.numeric(table(items$customer_id)[order_features$customer_id])

feature_vars <- c(
  "avg_spend_per_order", "items_per_order", "categories_per_order",
  "avg_item_price", "sd_item_price", "pct_cheap_items"
)

# --- Process 3: How do the six features compress into 2 buying-style factors? ---
# Use 2-factor varimax factanal(): items/categories correlate at 0.95 and price/SD at 0.80
features_complete <- order_features[complete.cases(order_features[, feature_vars]), ]
X <- scale(as.matrix(features_complete[, feature_vars]))

print(round(cor(X), 2))
fa2 <- factanal(X, factors = 2, rotation = "varimax", scores = "regression")
print(fa2$loadings, cutoff = 0.40)
# We thought 0.4 showed significant relations for the factors

var2 <- colSums(fa2$loadings^2) / ncol(X)
cat("Variance explained (Factor 1, Factor 2, Total):", round(c(var2, sum(var2)), 3), "\n")

# Intermediate visual check: factor loadings heatmap/bar view so the two styles are obvious
load_df <- data.frame(
  Feature = rep(rownames(fa2$loadings), 2),
  Factor = factor(c(rep("Factor 1: Price & Spend Level", 6),
                    rep("Factor 2: Basket Size & Variety", 6))),
  Loading = c(as.numeric(fa2$loadings[, 1]), as.numeric(fa2$loadings[, 2]))
)

p_fa <- ggplot(load_df, aes(x = reorder(Feature, Loading), y = Loading, fill = Loading > 0)) +
  geom_col(show.legend = FALSE) +
  geom_hline(yintercept = 0, color = "grey40") +
  coord_flip() +
  facet_wrap(~ Factor) +
  scale_fill_manual(values = c("TRUE" = "#4C78A8", "FALSE" = "#E45756")) +
  labs(
    title = "Varimax Factor Loadings of Shopping-Style Features",
    subtitle = "Factor 1: item price/spend (41.6%) | Factor 2: basket breadth (35.9%)",
    x = NULL,
    y = "Factor loading"
  ) +
  theme_minimal()
print(p_fa)

# --- Process 4: Save customer features and latent factor scores ---------------
scores <- as.data.frame(fa2$scores)
names(scores) <- c("factor1", "factor2")
scores$customer_id <- features_complete$customer_id

features <- merge(order_features, scores, by = "customer_id", all.x = TRUE, sort = FALSE)
write.csv(features, features_path, row.names = FALSE)

# Takeaway: Two varimax factors explain 77.5% of variance without order-count
# leakage, giving clean price-level (`factor1`) and basket-variety (`factor2`)
# scores for clustering (Stage 03) and logistic regression (Stage 04).
