#!/usr/bin/env Rscript
# Part I (proposal, confirmatory) — Stage 05: spend per order and overspending
# regressions.
#
# Proposal: check whether losing track of orders (underestimator = 1) connects
# to financial overspending. Raw annual spend would leak order volume, so we
# analyse:
#   - avg_spend_per_order (spend per order, price * quantity summed per order);
#   - overspending = residual of avg_spend_per_order after the expected spend
#     for customers with the same income, household size, account sharing and
#     self-reported frequency (baseline habits).
# 2021 life changes are split into negative shocks (job loss, divorce) and
# logistical changes (move, child, pregnancy) and crossed with underestimator
# using explicit interaction columns (the course lab creates interactions with
# multiplication in transform(), not `*`/`:` in formulas). Models are fitted on
# the full sample and on the smaller solo subsets, reporting cell sizes.
#
# Usage:
#   Rscript 05_regression.R [year] [customers.csv] [features.csv]
#
# Defaults: 2021, customers_<year>.csv, features_<year>.csv
#
# R scope note: base R lm/transform/plot constructs from the course labs;
# `match`, `write.csv`, `png`/`dev.off` and `sprintf` are necessary lookup/I/O
# helpers outside lab code.

options(stringsAsFactors = FALSE)

args <- commandArgs(trailingOnly = TRUE)
year           <- if (length(args) >= 1) as.integer(args[1]) else 2021L
customers_path <- if (length(args) >= 2) args[2] else sprintf("customers_%d.csv", year)
features_path  <- if (length(args) >= 3) args[3] else sprintf("features_%d.csv", year)

if (is.na(year)) stop("year must be a 4-digit calendar year, e.g. 2021")
for (p in c(customers_path, features_path)) {
  if (!file.exists(p)) stop(paste(p, "was not found (run earlier stages first)"))
}

customers <- read.csv(customers_path, check.names = FALSE, stringsAsFactors = FALSE,
                      colClasses = c("Survey ResponseID" = "character"))
features <- read.csv(features_path, check.names = FALSE, stringsAsFactors = FALSE,
                     colClasses = c(customer_id = "character"))

idx <- match(customers[["Survey ResponseID"]], features$customer_id)
customers$avg_spend_per_order <- features$avg_spend_per_order[idx]

# Analysis sample: defined underestimator and complete spend/controls.
reg_vars <- c("avg_spend_per_order", "underestimator", "Q-demos-income",
              "Q-amazon-use-hh-size", "Q-amazon-use-howmany",
              "Q-amazon-use-how-oft", "negative_shock", "logistical_shock")
complete_row <- rep(TRUE, nrow(customers))
for (v in reg_vars) complete_row <- complete_row & !is.na(customers[[v]])
dat <- customers[complete_row, , drop = FALSE]
dat$income <- factor(dat[["Q-demos-income"]])
dat$hh_size <- factor(dat[["Q-amazon-use-hh-size"]])
dat$howmany <- factor(dat[["Q-amazon-use-howmany"]])
dat$how_oft <- factor(dat[["Q-amazon-use-how-oft"]])
dat$underestimator <- as.numeric(dat$underestimator)
dat$solo_account <- as.integer(dat$solo_account)
dat$solo_household <- as.numeric(dat$solo_household)

# Explicit interaction columns (course convention: transform + multiplication).
dat <- transform(dat,
                 underest_neg = underestimator * negative_shock,
                 underest_logist = underestimator * logistical_shock)

# Expected spend per order for clients with the same income, household size,
# account sharing and baseline habits; overspending is the residual.
expected_fit <- lm(avg_spend_per_order ~ income + hh_size + howmany + how_oft,
                   data = dat)
dat$expected_spend <- fitted(expected_fit)
dat$overspending <- residuals(expected_fit)

cat(sprintf("year                  : %d\n", year))
cat(sprintf("regression sample     : %s (underestimator = 1: %s)\n",
            format(nrow(dat), big.mark = ","), sum(dat$underestimator)))
cat(sprintf("expected-spend model  : adj R2 = %.3f\n",
            summary(expected_fit)$adj.r.squared))
cat("\nSpend per order by underestimator x negative shock (full sample):\n")
print(round(sapply(split(dat$avg_spend_per_order,
                         list(dat$underestimator, dat$negative_shock)), mean), 2))
cat("\nCell counts:\n")
print(table(Underestimator = dat$underestimator,
            NegativeShock = dat$negative_shock))
cat("\nSpend per order by underestimator x logistical change (full sample):\n")
print(round(sapply(split(dat$avg_spend_per_order,
                         list(dat$underestimator, dat$logistical_shock)), mean), 2))
cat("\nOverspending mean by underestimator x negative shock (full sample):\n")
print(round(sapply(split(dat$overspending,
                         list(dat$underestimator, dat$negative_shock)), mean), 2))

# Formulas. In the solo subsets some control factors are constant (howmany in
# both, hh_size in solo account + solo household), so only varying controls are
# kept in the formula.
spend_formula_for <- function(sub) {
  controls <- c("income", "hh_size", "howmany", "how_oft")
  controls <- controls[vapply(controls, function(v) length(unique(sub[[v]])) > 1,
                              logical(1))]
  key <- paste(controls, collapse = "+")
  if (key == "income+hh_size+howmany+how_oft") {
    avg_spend_per_order ~ underestimator + negative_shock + logistical_shock +
      underest_neg + underest_logist + income + hh_size + howmany + how_oft
  } else if (key == "income+hh_size+how_oft") {
    avg_spend_per_order ~ underestimator + negative_shock + logistical_shock +
      underest_neg + underest_logist + income + hh_size + how_oft
  } else if (key == "income+how_oft") {
    avg_spend_per_order ~ underestimator + negative_shock + logistical_shock +
      underest_neg + underest_logist + income + how_oft
  } else {
    stop(paste("Unexpected control set:", key))
  }
}

fit_and_tidy <- function(formula, data, model_name) {
  fit <- lm(formula, data = data)
  co <- summary(fit)$coefficients
  ci <- confint(fit)
  data.frame(Model = model_name, Term = rownames(co),
             Estimate = co[, 1], StdError = co[, 2], t = co[, 3],
             p_value = co[, 4], CI_low = ci[, 1], CI_high = ci[, 2],
             n = nrow(data), AdjR2 = summary(fit)$adj.r.squared,
             row.names = NULL)
}

# Samples: full, solo account, solo account + solo household.
samples <- list(
  Full = rep(TRUE, nrow(dat)),
  Solo_account = dat$solo_account == 1L,
  Solo_account_household = dat$solo_account == 1L & dat$solo_household == 1L
)

coef_rows <- list()
fits <- list()
for (sname in names(samples)) {
  sub <- dat[samples[[sname]], ]
  cat(sprintf("\nSample %s: n = %d, underestimators = %d, neg-shock underestimators = %d\n",
              sname, nrow(sub), sum(sub$underestimator),
              sum(sub$underestimator * sub$negative_shock)))
  f_spend <- spend_formula_for(sub)
  f_over <- overspending ~ underestimator + negative_shock + logistical_shock +
    underest_neg + underest_logist
  fit_spend <- lm(f_spend, data = sub)
  fit_over <- lm(f_over, data = sub)
  fits[[paste(sname, "spend", sep = "_")]] <- fit_spend
  fits[[paste(sname, "over", sep = "_")]] <- fit_over
  coef_rows[[length(coef_rows) + 1]] <- fit_and_tidy(
    f_spend, sub, paste0(sname, ": spend per order"))
  coef_rows[[length(coef_rows) + 1]] <- fit_and_tidy(
    f_over, sub, paste0(sname, ": overspending"))
  cat("  spend per order: adj R2 =", round(summary(fit_spend)$adj.r.squared, 3),
      "| overspending: adj R2 =", round(summary(fit_over)$adj.r.squared, 3), "\n")
}

coef_table <- do.call(rbind, coef_rows)
write.csv(coef_table, sprintf("regression_coefs_%d.csv", year), row.names = FALSE)

# Print focal terms for the report.
focal <- c("underestimator", "negative_shock", "logistical_shock",
           "underest_neg", "underest_logist")
cat("\nFocal coefficients (estimate, 95% CI):\n")
print(coef_table[coef_table$Term %in% focal,
                 c("Model", "Term", "Estimate", "CI_low", "CI_high", "p_value")],
      row.names = FALSE, digits = 3)

# Group means table for spend per order and overspending, full and solo.
group_rows <- list()
for (sname in names(samples)) {
  sub <- dat[samples[[sname]], ]
  for (outcome in c("avg_spend_per_order", "overspending")) {
    for (ev in sort(unique(sub$negative_shock))) {
      for (u in sort(unique(sub$underestimator))) {
        rows <- sub$underestimator == u & sub$negative_shock == ev
        if (sum(rows) > 0L) {
          group_rows[[length(group_rows) + 1]] <- data.frame(
            Sample = sname, Outcome = outcome,
            Underestimator = u, Event = "Negative shock", EventValue = ev,
            Mean = mean(sub[[outcome]][rows]), N = sum(rows))
        }
      }
    }
    for (ev in sort(unique(sub$logistical_shock))) {
      for (u in sort(unique(sub$underestimator))) {
        rows <- sub$underestimator == u & sub$logistical_shock == ev
        if (sum(rows) > 0L) {
          group_rows[[length(group_rows) + 1]] <- data.frame(
            Sample = sname, Outcome = outcome,
            Underestimator = u, Event = "Logistical change", EventValue = ev,
            Mean = mean(sub[[outcome]][rows]), N = sum(rows))
        }
      }
    }
  }
}
group_table <- do.call(rbind, group_rows)
write.csv(group_table, sprintf("regression_group_means_%d.csv", year),
          row.names = FALSE)

# Diagnostics figure for the full-sample spend-per-order model.
dir.create("report/figures", showWarnings = FALSE, recursive = TRUE)
png(sprintf("report/figures/regression_diagnostics_%d.png", year),
    width = 1000, height = 900)
par(mfrow = c(2, 2))
plot(fits[["Full_spend"]])
par(mfrow = c(1, 1))
dev.off()

cat(sprintf("\noutput coefficients  : regression_coefs_%d.csv\n", year))
cat(sprintf("output group means   : regression_group_means_%d.csv\n", year))
cat(sprintf("figure               : report/figures/regression_diagnostics_%d.png\n", year))
