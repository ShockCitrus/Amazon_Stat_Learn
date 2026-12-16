#!/usr/bin/env Rscript
# Part I (proposal, confirmatory) — Stage 03: k-means buying-style profiles and
# the underestimator link.
#
# Following the proposal, we cluster customers on the standardised per-order
# features from stage 02 (no total-volume variables, so no order-count leak):
#   avg_spend_per_order, items_per_order, categories_per_order,
#   avg_item_price, sd_item_price, pct_cheap_items
# The course lab chooses K with an elbow plot and silhouette widths. We then
# check whether underestimators concentrate in a "low-price, high-variety"
# profile, overall and inside the solo-account subset (and solo account +
# solo household). Bootstrap percentile CIs (course S1) summarise the
# underestimator share per cluster.
#
# Usage:
#   Rscript 03_clustering.R [year] [features.csv] [customers.csv] [clusters.csv]
#
# Defaults: 2021, features_<year>.csv, customers_<year>.csv, clusters_<year>.csv
#
# R scope note: base R + cluster package constructs from the course labs;
# writing figures/output with png()/write.csv() is necessary I/O, not lab code.

suppressPackageStartupMessages(library(cluster))

args <- commandArgs(trailingOnly = TRUE)
year           <- if (length(args) >= 1) as.integer(args[1]) else 2021L
features_path  <- if (length(args) >= 2) args[2] else sprintf("features_%d.csv", year)
customers_path <- if (length(args) >= 3) args[3] else sprintf("customers_%d.csv", year)
clusters_path  <- if (length(args) >= 4) args[4] else sprintf("clusters_%d.csv", year)

if (is.na(year)) stop("year must be a 4-digit calendar year, e.g. 2021")
for (p in c(features_path, customers_path)) {
  if (!file.exists(p)) stop(paste(p, "was not found (run earlier stages first)"))
}

features <- read.csv(features_path, check.names = FALSE, stringsAsFactors = FALSE,
                     colClasses = c(customer_id = "character"))
customers <- read.csv(customers_path, check.names = FALSE, stringsAsFactors = FALSE,
                      colClasses = c("Survey ResponseID" = "character"))

feature_vars <- c("avg_spend_per_order", "items_per_order",
                  "categories_per_order", "avg_item_price",
                  "sd_item_price", "pct_cheap_items")

# Attach customer-level indicators by id (match is base R, outside lab code).
idx <- match(features$customer_id, customers[["Survey ResponseID"]])
if (anyNA(idx)) stop("features and customers files do not share customer ids")
features$underestimator <- customers$underestimator[idx]
features$solo_account <- customers$solo_account[idx]
features$solo_household <- customers$solo_household[idx]

# Complete rows only (sd_item_price is NA for single-item customers).
clust_data <- features[complete.cases(features[, feature_vars]), ]
X_scaled <- scale(as.matrix(clust_data[, feature_vars]))
cat(sprintf("year                  : %d\n", year))
cat(sprintf("customers clustered   : %s of %s (complete features)\n",
            format(nrow(clust_data), big.mark = ","),
            format(nrow(features), big.mark = ",")))

# Elbow plot: within-cluster sum of squares for K = 1..8.
set.seed(16487)
wcss <- numeric(8)
for (k in 1:8) {
  fit <- kmeans(X_scaled, centers = k, nstart = 25)
  wcss[k] <- fit$tot.withinss
}
cat("\nWCSS by K:\n")
print(round(wcss, 0))

# Silhouette comparison for K = 2..6 on the Euclidean distance matrix.
d <- dist(X_scaled)
sil_width <- numeric(5)
k_compare <- 2:6
set.seed(16487)
for (j in seq_along(k_compare)) {
  set.seed(16487)  # same starting point for each K, so K = 3 matches the final fit
  fit_k <- kmeans(X_scaled, centers = k_compare[j], nstart = 50)
  sil_k <- silhouette(fit_k$cluster, d)
  sil_width[j] <- mean(sil_k[, "sil_width"])
}
sil_table <- data.frame(K = k_compare, MeanSilhouette = round(sil_width, 3))
cat("\nMean silhouette width by K:\n")
print(sil_table)

# Chosen K = 3: interpretable three-profile structure (high-variety cheap
# baskets, high-ticket orders, small low-ticket orders); silhouette is close to
# the K = 2 maximum and the elbow bends around K = 3.
K <- 3
set.seed(16487)
km3 <- kmeans(X_scaled, centers = K, nstart = 50)

clust_data$cluster <- km3$cluster
cat("\nCluster sizes:\n")
print(km3$size)

# Cluster profiles in original units.
profiles <- aggregate(clust_data[, feature_vars],
                      by = list(cluster = km3$cluster), FUN = mean)
profiles$n <- as.numeric(table(km3$cluster)[as.character(profiles$cluster)])
cat("\nCluster profiles (original units):\n")
print(round(profiles[, -1], 2))

# Underestimator share by cluster, full sample and solo subsets, with bootstrap
# percentile CIs (B = 2000, course S1 resampling style).
share_ci <- function(x, B = 2000) {
  x <- x[!is.na(x)]
  if (length(x) == 0) return(c(Share = NA, Lower = NA, Upper = NA, N = 0))
  set.seed(124)
  boot <- replicate(B, mean(sample(x, size = length(x), replace = TRUE)))
  ci <- quantile(boot, c(0.025, 0.975))
  c(Share = mean(x), Lower = unname(ci[1]), Upper = unname(ci[2]), N = length(x))
}

samples <- list(
  Full = rep(TRUE, nrow(clust_data)),
  Solo_account = clust_data$solo_account == 1L,
  Solo_account_household = clust_data$solo_account == 1L & clust_data$solo_household == 1L
)

share_rows <- list()
for (sname in names(samples)) {
  sub <- clust_data[samples[[sname]], ]
  for (cl in sort(unique(clust_data$cluster))) {
    res <- share_ci(sub$underestimator[sub$cluster == cl])
    share_rows[[length(share_rows) + 1]] <- data.frame(
      Sample = sname, Cluster = cl, N = res["N"], UnderestimatorShare = res["Share"],
      Lower = res["Lower"], Upper = res["Upper"], row.names = NULL)
  }
}
shares <- do.call(rbind, share_rows)
cat("\nUnderestimator share by cluster (bootstrap 95% CI):\n")
print(transform(shares, N = as.integer(N),
                UnderestimatorShare = round(UnderestimatorShare, 3),
                Lower = round(Lower, 3), Upper = round(Upper, 3)))

# Cross-tab of cluster vs underestimator for the full sample.
cat("\nCluster x underestimator (full sample):\n")
print(table(Cluster = clust_data$cluster, Underestimator = clust_data$underestimator,
            useNA = "ifany"))

# Save cluster membership and profiles (local CSV outputs, gitignored).
write.csv(data.frame(customer_id = clust_data$customer_id,
                     cluster = clust_data$cluster),
          clusters_path, row.names = FALSE)
write.csv(profiles, sprintf("cluster_profiles_%d.csv", year), row.names = FALSE)
write.csv(shares, sprintf("cluster_shares_%d.csv", year), row.names = FALSE)

# Figures for the report.
dir.create("report/figures", showWarnings = FALSE, recursive = TRUE)
png(sprintf("report/figures/elbow_%d.png", year), width = 800, height = 500)
plot(1:8, wcss, type = "b", pch = 19, xlab = "Number of clusters K",
     ylab = "Within-cluster sum of squares", main = "K-means: elbow plot")
dev.off()

sil_km3 <- silhouette(km3$cluster, d)
sil_df <- data.frame(cluster = sil_km3[, "cluster"],
                     width = sil_km3[, "sil_width"])
sil_df <- sil_df[order(sil_df$cluster, -sil_df$width), ]
sil_df$index <- seq_len(nrow(sil_df))
sil_cols <- c("grey35", "grey55", "grey75")[sil_df$cluster]
png(sprintf("report/figures/silhouette_%d.png", year), width = 800, height = 500)
plot(sil_df$index, sil_df$width, type = "h", col = sil_cols, lwd = 1,
     xlab = "Customers (sorted within cluster)", ylab = "Silhouette width",
     main = "Silhouette plot: K-means (K = 3)", ylim = c(-0.2, 1))
abline(h = mean(sil_df$width), lty = 2, col = "red")
abline(h = 0, col = "grey70")
legend("bottomright", legend = c(paste("Cluster", 1:3),
                                 sprintf("Average = %.3f", mean(sil_df$width))),
       col = c("grey35", "grey55", "grey75", "red"),
       lty = c(1, 1, 1, 2), lwd = c(2, 2, 2, 1), bty = "n")
dev.off()

pca_display <- prcomp(X_scaled)
png(sprintf("report/figures/clusters_pca_%d.png", year), width = 800, height = 600)
plot(pca_display$x[, 1], pca_display$x[, 2], col = km3$cluster + 1, pch = 19,
     xlab = "PC1", ylab = "PC2", main = "K-means clusters (K = 3) in PCA space")
legend("topleft", legend = paste("Cluster", 1:K), col = 2:(K + 1),
       pch = 19, bty = "n")
dev.off()

cat(sprintf("\noutput clusters       : %s\n", clusters_path))
cat("figures               : report/figures/elbow_", year, ".png, silhouette_",
    year, ".png, clusters_pca_", year, ".png\n", sep = "")
