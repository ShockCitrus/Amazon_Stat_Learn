#!/usr/bin/env Rscript
# Part I (proposal, confirmatory) — Stage 05: spend per order / overspending.
# Purpose: test whether underestimating order frequency connects to financial
# overspending. Raw annual spend would leak order volume, so we regress
# `avg_spend_per_order`, and define `overspending` as its residual after the
# spend expected from income, household, sharing and reported frequency.
#
# Usage: Rscript 05_regression.R [year] [customers.csv] [features.csv]
# Defaults: 2021, customers_<year>.csv, features_<year>.csv
#
# Scope note: outside the labs: `commandArgs`/`sprintf` (CLI), `match` (lookup),
# `dir.create` (figures), `png`/`dev.off`, `write.csv`; `rstandard`,
# `hatvalues`/`cooks.distance`, `qnorm`/`ppoints` and `lowess` for diagnostic
# figure data (D032). ggplot2 constructs beyond the S1 examples are approved by
# D032.

suppressPackageStartupMessages(library(ggplot2))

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
# Explicit income levels: "$150,000 or more" is the reference (factor() would
# otherwise sort alphabetically and use "$100,000 - $149,999").
dat$income <- factor(dat[["Q-demos-income"]],
                     levels = c("$150,000 or more", "$100,000 - $149,999",
                                "$75,000 - $99,999", "$50,000 - $74,999",
                                "$25,000 - $49,999", "Less than $25,000",
                                "Prefer not to say"))
dat$hh_size <- factor(dat[["Q-amazon-use-hh-size"]])
dat$howmany <- factor(dat[["Q-amazon-use-howmany"]])
dat$how_oft <- factor(dat[["Q-amazon-use-how-oft"]])
dat$underestimator <- as.numeric(dat$underestimator)
dat$solo_account <- as.integer(dat$solo_account)
dat$solo_household <- as.numeric(dat$solo_household)

# ---- Overspending definition ----
# Explicit interaction columns (course convention: transform + multiplication).
dat <- transform(dat,
                 underest_neg = underestimator * negative_shock,
                 underest_logist = underestimator * logistical_shock)

# Expected spend given income, household, sharing and habits; overspending is
# the residual.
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

# Formulas; keep only the controls that vary in each subset (howmany is
# constant in both solo subsets, hh_size also in solo account + household).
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

fit_and_tidy <- function(fit, model_name) {
  co <- summary(fit)$coefficients
  ci <- confint(fit)
  data.frame(Model = model_name, Term = rownames(co),
             Estimate = co[, 1], StdError = co[, 2], t = co[, 3],
             p_value = co[, 4], CI_low = ci[, 1], CI_high = ci[, 2],
             n = nrow(fit$model), AdjR2 = summary(fit)$adj.r.squared,
             row.names = NULL)
}

# ---- Fits ----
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
    fit_spend, paste0(sname, ": spend per order"))
  coef_rows[[length(coef_rows) + 1]] <- fit_and_tidy(
    fit_over, paste0(sname, ": overspending"))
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

# ---- Output ----
# Diagnostics figure for the full-sample spend-per-order model (ggplot2, D032).
# The four panels mirror plot.lm(), but all drawing is done with ggplot2.
dir.create("report/figures", showWarnings = FALSE, recursive = TRUE)
fit_diag <- fits[["Full_spend"]]
diag_fitted <- as.numeric(fitted(fit_diag))
diag_resid <- as.numeric(residuals(fit_diag))
diag_std <- as.numeric(rstandard(fit_diag))
diag_leverage <- as.numeric(hatvalues(fit_diag))
diag_cooks <- as.numeric(cooks.distance(fit_diag))
diag_n <- length(diag_fitted)
diag_obs <- seq_len(diag_n)
diag_panels <- c("Residuals vs fitted", "Normal Q-Q", "Scale-location",
                 "Residuals vs leverage")
panel_factor <- function(x) factor(x, levels = diag_panels)

qq_ord <- order(diag_std)
diag_long <- rbind(
  data.frame(Panel = panel_factor(diag_panels[1]), x = diag_fitted,
             y = diag_resid, observation = diag_obs, cooks = diag_cooks),
  data.frame(Panel = panel_factor(diag_panels[2]), x = qnorm(ppoints(diag_n)),
             y = diag_std[qq_ord], observation = qq_ord, cooks = diag_cooks[qq_ord]),
  data.frame(Panel = panel_factor(diag_panels[3]), x = diag_fitted,
             y = sqrt(abs(diag_std)), observation = diag_obs, cooks = diag_cooks),
  data.frame(Panel = panel_factor(diag_panels[4]), x = diag_leverage,
             y = diag_std, observation = diag_obs, cooks = diag_cooks)
)

# Reference lines and lowess smooths are computed as data, not drawn with
# base graphics. This also avoids adding a smoothing/package dependency.
diag_zero <- data.frame(
  Panel = panel_factor(c(diag_panels[1], diag_panels[4])),
  yintercept = 0
)
qq_probs <- c(0.25, 0.75)
qq_x_ref <- qnorm(qq_probs)
qq_y_ref <- as.numeric(quantile(diag_std, probs = qq_probs, na.rm = TRUE))
qq_slope <- diff(qq_y_ref) / diff(qq_x_ref)
qq_intercept <- qq_y_ref[1] - qq_slope * qq_x_ref[1]
diag_qq_line <- data.frame(Panel = panel_factor(diag_panels[2]),
                           intercept = qq_intercept, slope = qq_slope)

# Cook's distance contours for the leverage panel. For standardized residuals,
# D = r^2 * h / (p * (1 - h)); solve for r at D = 0.5 and D = 1.
cook_levels <- c(0.5, 1)
h_positive <- diag_leverage[is.finite(diag_leverage) & diag_leverage > 0]
h_grid <- seq(min(h_positive), min(max(h_positive), 1 - 1e-6), length.out = 200)
diag_y_limit <- max(abs(diag_std), na.rm = TRUE)
cook_rows <- list()
for (level in cook_levels) {
  y_grid <- sqrt(level * fit_diag$rank * (1 - h_grid) / h_grid)
  for (sign in c(-1, 1)) {
    y <- sign * y_grid
    keep <- is.finite(y) & abs(y) <= diag_y_limit
    if (any(keep)) {
      cook_rows[[length(cook_rows) + 1L]] <- data.frame(
        Panel = panel_factor(diag_panels[4]), x = h_grid[keep], y = y[keep],
        Level = factor(level, levels = cook_levels),
        Curve = paste(level, sign))
    }
  }
}
diag_cook_lines <- do.call(rbind, cook_rows)

smooth_rows <- list()
for (panel in c(diag_panels[1], diag_panels[3], diag_panels[4])) {
  d <- diag_long[diag_long$Panel == panel, , drop = FALSE]
  d <- d[is.finite(d$x) & is.finite(d$y), , drop = FALSE]
  if (nrow(d) > 1L) {
    sm <- lowess(d$x, d$y)
    smooth_rows[[length(smooth_rows) + 1L]] <- data.frame(
      Panel = panel_factor(panel), x = sm$x, y = sm$y)
  }
}
diag_smooth <- do.call(rbind, smooth_rows)

# Label the three most extreme observations in each panel; in the leverage
# panel use Cook's distance, as plot.lm() does.
label_rows <- list()
for (panel in diag_panels) {
  d <- diag_long[diag_long$Panel == panel, , drop = FALSE]
  ordering <- if (panel == diag_panels[4]) {
    order(d$cooks, decreasing = TRUE, na.last = TRUE)
  } else {
    order(abs(d$y), decreasing = TRUE, na.last = TRUE)
  }
  keep <- ordering[seq_len(min(3L, length(ordering)))]
  label_rows[[length(label_rows) + 1L]] <- d[keep, , drop = FALSE]
}
diag_labels <- do.call(rbind, label_rows)
diag_leverage_points <- diag_long[diag_long$Panel == diag_panels[4], , drop = FALSE]

p_diag <- ggplot(diag_long, aes(x = x, y = y)) +
  geom_point(size = 1.2, alpha = 0.45) +
  geom_line(data = diag_smooth, aes(x = x, y = y), inherit.aes = FALSE,
            colour = "#D55E00", linewidth = 0.7) +
  geom_hline(data = diag_zero, aes(yintercept = yintercept), inherit.aes = FALSE,
             linetype = "dashed", colour = "grey60") +
  geom_abline(data = diag_qq_line, aes(intercept = intercept, slope = slope),
              inherit.aes = FALSE, linetype = "dotted", colour = "grey50") +
  geom_line(data = diag_cook_lines,
            aes(x = x, y = y, group = Curve, linetype = Level),
            inherit.aes = FALSE, colour = "grey65", linewidth = 0.5) +
  scale_linetype_manual(values = c("0.5" = "dotted", "1" = "dashed"), guide = "none") +
  geom_point(data = diag_leverage_points, aes(size = cooks),
             colour = "#2C7FB8", alpha = 0.45) +
  scale_size_continuous(range = c(1, 4), guide = "none") +
  geom_text(data = diag_labels, aes(x = x, y = y, label = observation),
            inherit.aes = FALSE, size = 3, vjust = -0.4, check_overlap = TRUE) +
  facet_wrap(~ Panel, scales = "free", ncol = 2) +
  labs(x = NULL, y = NULL,
       title = "Regression diagnostics: spend per order (full sample)",
       caption = paste0("Axes: fitted/residual; theoretical quantile/standardized residual; ",
                        "fitted/sqrt(|standardized residual|); leverage/standardized residual. ",
                        "Curves in the last panel = Cook's distance 0.5/1; blue point size = Cook's distance.")) +
  theme_minimal() +
  theme(strip.text = element_text(face = "bold"),
        plot.caption = element_text(hjust = 0, size = 9))
png(sprintf("report/figures/regression_diagnostics_%d.png", year),
    width = 1100, height = 900)
print(p_diag)
dev.off()

cat(sprintf("\noutput coefficients  : regression_coefs_%d.csv\n", year))
cat(sprintf("output group means   : regression_group_means_%d.csv\n", year))
cat(sprintf("figure               : report/figures/regression_diagnostics_%d.png\n", year))
