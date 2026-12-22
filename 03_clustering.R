# ==============================================================================
# Question 3: Do underestimators concentrate in a "low-price,
# high-variety" buying profile—even among solo-account shoppers?
#
# We expect customers buying cheap everyday items in multi-item baskets lose
# track much more often than rare high-ticket buyers—and this holds even when
# no one shares the account. K-means + bootstrap 95% CIs (Wine & Penguins labs)
# lets us test this without leaking `underestimator` into the clusters.
# ==============================================================================

library(ggplot2)
library(cluster)

if (!exists("year") || !is.numeric(year) || length(year) != 1 || is.na(year)) year <- 2021
year <- as.integer(year)

# Reuse results from earlier scripts only if they are valid for this year
# (non-NULL integer year attributes and matching customer IDs); otherwise rebuild.
stage_objects_valid <- function() {
  feat_ok <- exists("features") && is.data.frame(features) &&
    is.integer(attr(features, "year")) && identical(attr(features, "year"), year)
  cust_ok <- exists("customers") && is.data.frame(customers) &&
    is.integer(attr(customers, "year")) && identical(attr(customers, "year"), year)
  feat_ok && cust_ok && setequal(customers[["Survey ResponseID"]], features$customer_id)
}
if (!stage_objects_valid()) {
  source("02_features.R")
}
if (!stage_objects_valid()) {
  stop("03_clustering.R: features/customers are missing, invalid, or do not match year ",
       year, " after sourcing 02_features.R.")
}

# --- Process 1: How do we prepare unlabeled buying-style data? ----------------
cust_flags <- customers[, c("Survey ResponseID", "n_orders", "underestimator", "solo_account", "solo_household")]
names(cust_flags)[1] <- "customer_id"
merged_feat <- merge(features, cust_flags, by = "customer_id", all.x = TRUE, sort = FALSE)

feature_vars <- c(
  "avg_spend_per_order", "items_per_order", "categories_per_order",
  "avg_item_price", "sd_item_price", "pct_cheap_items"
)

clust_data <- merged_feat[complete.cases(merged_feat[, feature_vars]), ]
if (nrow(clust_data) == 0) {
  stop("03_clustering.R: no complete customer feature rows available for clustering in year ", year, ".")
}
if (nrow(clust_data) < 6) {
  stop("03_clustering.R: need at least 6 complete customers to evaluate K = 1..6; found ",
       nrow(clust_data), ".")
}
# Scale first because avg_spend_per_order is in dollars while pct_cheap_items is 0-1
X_scaled <- scale(as.matrix(clust_data[, feature_vars]))

# --- Process 2: How many distinct buying profiles exist (K selection)? --------
set.seed(16487)
wcss <- numeric(6)
for (k in 1:6) {
  wcss[k] <- kmeans(X_scaled, centers = k, nstart = 25)$tot.withinss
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
  km_k <- kmeans(X_scaled, centers = k, nstart = 50)
  sil_k <- silhouette(km_k$cluster, dist(X_scaled))
  sil_compare$MeanSilhouette[sil_compare$K == k] <- round(mean(sil_k[, "sil_width"]), 3)
}
cat("Mean silhouette widths by K:\n")
print(sil_compare, row.names = FALSE)

# --- Process 3: What are the 3 K-means buying styles in real units? -----------
# K = 3 chosen for interpretability (see WCSS and silhouette diagnostics);
# nstart = 50 avoids bad random starts
K <- 3
set.seed(16487)
km3 <- kmeans(X_scaled, centers = K, nstart = 50)
clust_data$cluster <- km3$cluster

if (K >= 2) {
  sil_km3 <- silhouette(km3$cluster, dist(X_scaled))
  cat("Mean silhouette width (K = 3):", round(mean(sil_km3[, "sil_width"]), 3), "\n")
}

profiles <- aggregate(clust_data[, feature_vars], by = list(cluster = clust_data$cluster), FUN = mean)
profiles$n <- as.numeric(table(clust_data$cluster)[as.character(profiles$cluster)])
print(round(profiles[, -1], 2))

# Identify cluster profiles dynamically by centroid means so labels stay right if K-means renumbers clusters
if (K != 3 || nrow(profiles) != 3) {
  stop("03_clustering.R: expected 3 non-empty clusters for profile labeling, found ",
       nrow(profiles), ".")
}
high_ticket_id <- profiles$cluster[which.max(profiles$avg_item_price)]
rem_clusters <- profiles[profiles$cluster != high_ticket_id, ]
high_var_id <- rem_clusters$cluster[which.max(rem_clusters$items_per_order)]
routine_id <- setdiff(profiles$cluster, c(high_ticket_id, high_var_id))
if (length(routine_id) != 1) {
  stop("03_clustering.R: could not uniquely identify the remaining cluster (length ",
       length(routine_id), ").")
}
cluster_order <- c(high_ticket_id, high_var_id, routine_id)

# Compute annual spend and order share by cluster so commercial takeaways live in the code
clust_data$total_spend <- clust_data$n_orders * clust_data$avg_spend_per_order
rev_by_cl <- tapply(clust_data$total_spend, clust_data$cluster, sum)
ord_by_cl <- tapply(clust_data$n_orders, clust_data$cluster, sum)
non_high_ticket_ids <- as.character(c(high_var_id, routine_id))
cat(sprintf("High-variety cheap + everyday clusters (IDs %s) share of clustered revenue: %.1f%% ($%.0f of $%.0f) | share of orders: %.1f%%\n",
            paste(c(high_var_id, routine_id), collapse = " and "),
            100 * sum(rev_by_cl[non_high_ticket_ids]) / sum(rev_by_cl),
            sum(rev_by_cl[non_high_ticket_ids]), sum(rev_by_cl),
            100 * sum(ord_by_cl[non_high_ticket_ids]) / sum(ord_by_cl)))

# --- Process 4: Does underestimation concentrate in cheap/routine clusters? ---
# 2,000 bootstrap resamples runs fast and gives stable 95% confidence intervals
bootstrap_share_ci <- function(x, B = 2000) {
  x <- x[!is.na(x)]
  n <- length(x)
  if (n == 0) return(c(Share = NA, Lower = NA, Upper = NA, N = 0))
  boot_vals <- numeric(B)
  for (b in 1:B) {
    boot_vals[b] <- mean(sample(x, size = n, replace = TRUE))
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
# excluded). The bootstrap CIs are within-cluster percentile intervals over those
# defined outcomes only; they ignore cluster-assignment and factor-analysis
# uncertainty, and small solo + household cells may be coarse.
print(shares, row.names = FALSE)

shares$ClusterLabel <- factor(
  shares$Cluster,
  levels = cluster_order,
  labels = paste0("Cluster ", cluster_order, "\n", c("(High-ticket)", "(High-variety cheap)", "(Everyday / remaining)"))
)
shares$SampleLabel <- factor(
  shares$Sample,
  levels = c("Full", "Solo_account", "Solo_account_household"),
  labels = c("Full sample", "Solo account", "Solo account + household")
)

ht_pct <- round(100 * shares$UnderestimatorShare[shares$Sample == "Full" & shares$Cluster == high_ticket_id], 1)
other_pct <- range(round(100 * shares$UnderestimatorShare[shares$Sample == "Full" & shares$Cluster != high_ticket_id], 1))

p_shares <- ggplot(shares, aes(x = ClusterLabel, y = 100 * UnderestimatorShare, color = SampleLabel)) +
  geom_point(position = position_dodge(width = 0.4), size = 3) +
  geom_errorbar(aes(ymin = 100 * Lower, ymax = 100 * Upper),
                position = position_dodge(width = 0.4), width = 0.2, linewidth = 0.8) +
  labs(
    title = "Underestimator Rate by Buying Style (with 95% Bootstrap CIs)",
    subtitle = paste0("High-ticket profile underestimation: ", ht_pct, "% vs. other profiles: ", other_pct[1], "%-", other_pct[2], "%"),
    x = NULL,
    y = "Underestimators (%)",
    color = "Sample"
  ) +
  theme_minimal()
print(p_shares)

write.csv(data.frame(customer_id = clust_data$customer_id, cluster = clust_data$cluster),
          paste0("clusters_", year, ".csv"), row.names = FALSE)
write.csv(profiles, paste0("cluster_profiles_", year, ".csv"), row.names = FALSE)
write.csv(shares, paste0("cluster_shares_", year, ".csv"), row.names = FALSE)

# Cluster underestimator shares are descriptive (computed and printed above);
# their bootstrap CIs ignore cluster-assignment/FA uncertainty and should not be
# read as causal or mechanistic evidence.
