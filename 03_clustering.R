#!/usr/bin/env Rscript
# Part I (proposal, confirmatory) — Stage 03: k-means buying-style profiles.
# Purpose: cluster customers on the standardised stage-02 features (no totals, so
# no order-volume leak), choose K with an elbow plot and silhouette widths, then
# test whether underestimators concentrate in a profile (full and solo subsets).
#
# Usage: Rscript 03_clustering.R [year] [features.csv] [customers.csv] [clusters.csv]
# Defaults: 2021, features_<year>.csv, customers_<year>.csv, clusters_<year>.csv
#
# Scope note: outside the labs: `commandArgs`/`sprintf` (CLI), `match` (lookup),
# `normalizePath` (output guard), `dir.create` (figures), `png`/`dev.off`,
# `write.csv`. ggplot2 figure constructs beyond the S1 examples are approved by
# D032.

suppressPackageStartupMessages({
  library(cluster)
  library(ggplot2)
})

args <- commandArgs(trailingOnly = TRUE)
year           <- if (length(args) >= 1) as.integer(args[1]) else 2021L
features_path  <- if (length(args) >= 2) args[2] else sprintf("features_%d.csv", year)
customers_path <- if (length(args) >= 3) args[3] else sprintf("customers_%d.csv", year)
clusters_path  <- if (length(args) >= 4) args[4] else sprintf("clusters_%d.csv", year)

if (is.na(year)) stop("year must be a 4-digit calendar year, e.g. 2021")
for (p in c(features_path, customers_path)) {
  if (!file.exists(p)) stop(paste(p, "was not found (run earlier stages first)"))
}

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
check_output_path(clusters_path, c(features_path, customers_path))

features <- read.csv(features_path, check.names = FALSE, stringsAsFactors = FALSE,
                     colClasses = c(customer_id = "character"))
customers <- read.csv(customers_path, check.names = FALSE, stringsAsFactors = FALSE,
                      colClasses = c("Survey ResponseID" = "character"))

# Same six features as stage 02 (no totals, so no order-volume leak).
feature_vars <- c("avg_spend_per_order", "items_per_order",
                  "categories_per_order", "avg_item_price",
                  "sd_item_price", "pct_cheap_items")

# Attach customer-level indicators by id (match is base R, outside lab code).
idx <- match(features$customer_id, customers[["Survey ResponseID"]])
if (any(is.na(idx))) stop("features and customers files do not share customer ids")
features$underestimator <- customers$underestimator[idx]
features$solo_account <- customers$solo_account[idx]
features$solo_household <- customers$solo_household[idx]

# Complete rows only (sd_item_price is NA for single-item customers).
complete_row <- rep(TRUE, nrow(features))
for (v in feature_vars) complete_row <- complete_row & !is.na(features[[v]])
clust_data <- features[complete_row, , drop = FALSE]
X_scaled <- scale(as.matrix(clust_data[, feature_vars]))
cat(sprintf("year                  : %d\n", year))
cat(sprintf("customers clustered   : %s of %s (complete features)\n",
            format(nrow(clust_data), big.mark = ","),
            format(nrow(features), big.mark = ",")))

# ---- K choice ----
# Elbow plot: within-cluster sum of squares for K = 1..8.
set.seed(16487)
wcss <- numeric(8)
for (k in 1:8) {
  fit <- kmeans(X_scaled, centers = k, nstart = 25)
  wcss[k] <- fit$tot.withinss
}
cat("\nWCSS by K:\n")
print(round(wcss, 0))

# Silhouette for K = 2..6; the K = 3 fit is reused for the final profiles.
d <- dist(X_scaled)
sil_width <- numeric(5)
k_compare <- 2:6
km3 <- NULL
for (j in seq_along(k_compare)) {
  set.seed(16487)  # same starting point for each K
  fit_k <- kmeans(X_scaled, centers = k_compare[j], nstart = 50)
  sil_k <- silhouette(fit_k$cluster, d)
  sil_width[j] <- mean(sil_k[, "sil_width"])
  if (k_compare[j] == 3) {
    km3 <- fit_k      # chosen fit, reused below instead of refitting
    sil_km3 <- sil_k  # its silhouette, reused for the figure
  }
}
sil_table <- data.frame(K = k_compare, MeanSilhouette = round(sil_width, 3))
cat("\nMean silhouette width by K:\n")
print(sil_table)

# Chosen K = 3: three interpretable profiles (high-variety cheap baskets,
# high-ticket orders, small low-ticket orders); silhouette close to the K = 2
# maximum and the elbow bends around K = 3.
K <- 3

clust_data$cluster <- km3$cluster
cat("\nCluster sizes:\n")
print(km3$size)

# Cluster profiles in original units.
cluster_levels <- sort(unique(km3$cluster))
profile_rows <- lapply(cluster_levels, function(cl) {
  sapply(clust_data[clust_data$cluster == cl, feature_vars, drop = FALSE], mean)
})
profiles <- data.frame(cluster = cluster_levels, do.call(rbind, profile_rows),
                       row.names = NULL)
profiles$n <- as.numeric(table(km3$cluster)[as.character(profiles$cluster)])
cat("\nCluster profiles (original units):\n")
print(round(profiles[, -1], 2))

# Underestimator share by cluster, full and solo subsets, bootstrap percentile
# CIs (B = 2000).
share_ci <- function(x, B = 2000) {
  x <- x[!is.na(x)]
  if (length(x) == 0) return(c(Share = NA, Lower = NA, Upper = NA, N = 0))
  set.seed(124)
  boot <- replicate(B, mean(sample(x, size = length(x), replace = TRUE)))
  ci <- quantile(boot, c(0.025, 0.975))
  c(Share = mean(x), Lower = ci[[1]], Upper = ci[[2]], N = length(x))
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

# ---- Output ----
# Cluster membership and profiles (local CSVs).
write.csv(data.frame(customer_id = clust_data$customer_id,
                     cluster = clust_data$cluster),
          clusters_path, row.names = FALSE)
write.csv(profiles, sprintf("cluster_profiles_%d.csv", year), row.names = FALSE)
write.csv(shares, sprintf("cluster_shares_%d.csv", year), row.names = FALSE)

# Figures for the report (ggplot2, D032).
dir.create("report/figures", showWarnings = FALSE, recursive = TRUE)

elbow_df <- data.frame(K = 1:8, WCSS = wcss)
p_elbow <- ggplot(elbow_df, aes(x = K, y = WCSS)) +
  geom_line(linewidth = 0.8) +
  geom_point(size = 2) +
  scale_x_continuous(breaks = 1:8) +
  labs(x = "Number of clusters K", y = "Within-cluster sum of squares",
       title = "K-means: elbow plot") +
  theme_minimal()
png(sprintf("report/figures/elbow_%d.png", year), width = 800, height = 500)
print(p_elbow)
dev.off()

# Sort widths within each cluster, as plot.silhouette() did, but draw the
# bars with ggplot2 so the figure does not depend on base graphics.
sil_df <- data.frame(
  cluster = factor(sil_km3[, "cluster"], levels = cluster_levels,
                   labels = paste("Cluster", cluster_levels)),
  sil_width = as.numeric(sil_km3[, "sil_width"])
)
sil_df <- sil_df[order(sil_df$cluster, -sil_df$sil_width), , drop = FALSE]
sil_df$observation <- seq_len(nrow(sil_df))
sil_mean <- mean(sil_df$sil_width)
p_sil <- ggplot(sil_df, aes(x = observation, y = sil_width)) +
  geom_col(aes(fill = cluster), width = 1, show.legend = FALSE) +
  geom_hline(yintercept = sil_mean, linetype = "dashed", colour = "grey35") +
  facet_wrap(~ cluster, scales = "free_x") +
  scale_y_continuous(limits = c(-1, 1)) +
  labs(x = NULL, y = "Silhouette width",
       title = sprintf("Silhouette plot: K-means (K = %d)", K),
       subtitle = sprintf("n = %s; average silhouette width = %.2f",
                          format(nrow(sil_df), big.mark = ","), sil_mean)) +
  theme_minimal() +
  theme(axis.text.x = element_blank(), axis.ticks.x = element_blank())
png(sprintf("report/figures/silhouette_%d.png", year), width = 1000, height = 500)
print(p_sil)
dev.off()

pca_display <- prcomp(X_scaled)
pca_df <- data.frame(PC1 = pca_display$x[, 1], PC2 = pca_display$x[, 2],
                     Cluster = factor(km3$cluster))
p_pca <- ggplot(pca_df, aes(x = PC1, y = PC2, colour = Cluster)) +
  geom_point(size = 1.8, alpha = 0.75) +
  coord_equal() +
  labs(x = "PC1", y = "PC2", colour = "Cluster",
       title = sprintf("K-means clusters (K = %d) in PCA space", K)) +
  theme_minimal()
png(sprintf("report/figures/clusters_pca_%d.png", year), width = 800, height = 600)
print(p_pca)
dev.off()

cat(sprintf("\noutput clusters       : %s\n", clusters_path))
cat("figures               : report/figures/elbow_", year, ".png, silhouette_",
    year, ".png, clusters_pca_", year, ".png\n", sep = "")
