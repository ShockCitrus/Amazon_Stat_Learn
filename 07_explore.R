#!/usr/bin/env Rscript
# Part II (exploratory, not in the original proposal) — Stage 07: alternative
# questions on calibration, spending and reporting bias. This script does not
# replace stages 02-05.
#
# Questions explored:
#   1. Direction of misreporting: over-report / accurate / under-report against
#      the three actual order-rate categories (<5, 5-10, >10 orders/month),
#      instead of the rare binary `underestimator`.
#   2. Who misreports: logistic model for any misreporting and a multinomial
#      model for the three directions; continuous log(actual / reported).
#   3. Financial exposure: total spend and spend/income by direction, raw and
#      within a tight order-volume window.
#   4. Routine vs impulse buying: repeat ASINs, category diversity, bulk,
#      gift cards, consumable spend, other-state shipping, order regularity,
#      raw and within the same volume window (volume is a strong confounder).
#   5. Life shocks / vulnerabilities as main effects on orders and spend/income.
#   6. 2022 change and survey respondents without 2021 orders.
#
# Usage:
#   Rscript 07_explore.R
# Requires the local outputs of stages 01-03 for 2021 and 2022.
#
# R scope note: base R + dplyr/ggplot2 constructs from the course labs plus
# necessary helpers outside the labs: write.csv/png/dev.off output, as.Date/
# format dates, match lookups, grepl/state.name/state.abb recodes,
# cor(method = "spearman"), confint.default/pnorm multinomial summaries and
# multinom(maxit = 300) convergence. See docs/decisions.md D012, D016.

suppressPackageStartupMessages({
  library(dplyr)
  library(ggplot2)
  library(nnet)
})

options(stringsAsFactors = FALSE)
dir.create("report/figures", showWarnings = FALSE, recursive = TRUE)

cust <- read.csv("customers_2021.csv", check.names = FALSE,
                 colClasses = c("Survey ResponseID" = "character"))
feat <- read.csv("features_2021.csv", check.names = FALSE,
                 colClasses = c(customer_id = "character"))
clust <- read.csv("clusters_2021.csv", check.names = FALSE,
                  colClasses = c(customer_id = "character"))
survey <- read.csv("survey.csv", check.names = FALSE,
                   colClasses = c("Survey ResponseID" = "character"))
c2022 <- read.csv("customers_2022.csv", check.names = FALSE,
                  colClasses = c("Survey ResponseID" = "character"))
items <- read.csv("amazon_2021.csv", check.names = FALSE)

# ---------------------------------------------------------------------------
# Per-customer transaction metrics from the 2021 item-level file.
# ---------------------------------------------------------------------------
items$price <- as.numeric(items[["Purchase Price Per Unit"]])
items$qty <- as.numeric(items$Quantity)
items$spend <- items$price * items$qty
items$order_date <- as.Date(items[["Order Date"]])
items$Category[items$Category == ""] <- NA_character_
names(items)[names(items) == "Survey ResponseID"] <- "id"

home_key <- c(state.name, "District of Columbia")
home_val <- c(state.abb, "DC")
home_state <- home_val[match(cust[["Q-demos-state"]], home_key)]
names(home_state) <- cust[["Survey ResponseID"]]
items$home_state <- as.character(home_state[items$id])
items$other_state <- !is.na(items$home_state) &
  items[["Shipping Address State"]] != items$home_state

consumable_pattern <- paste0("PET_FOOD|GROCERY|FOOD|VEGETABLE|NUTRITIONAL_SUPPLEMENT|",
                             "HEALTH_PERSONAL_CARE|MEDICATION|COFFEE|DRINK|SKIN_MOISTURIZER|",
                             "TOILETRY|PAPER|CLEANING|BABY|DIAPER|HOUSEHOLD|VITAMIN|SUPPLEMENT")
items$consumable <- !is.na(items$Category) &
  grepl(consumable_pattern, items$Category, ignore.case = TRUE)
items$is_gift_card <- !is.na(items$Category) & items$Category == "GIFT_CARD"
items$is_bulk <- items$qty > 1

agg <- items %>%
  group_by(id) %>%
  summarise(
    total_spend = sum(spend, na.rm = TRUE),
    n_rows = sum(!is.na(price)),
    n_asin = length(unique(`ASIN/ISBN (Product Code)`)),
    n_cat = length(unique(Category[!is.na(Category)])),
    repeat_row_share = 1 - n_asin / sum(!is.na(price)),
    bulk_row_share = mean(is_bulk, na.rm = TRUE),
    gift_card_any = as.integer(sum(is_gift_card) > 0),
    gift_card_spend_share = sum(spend[is_gift_card], na.rm = TRUE) / sum(spend, na.rm = TRUE),
    consumable_spend_share = sum(spend[consumable], na.rm = TRUE) / sum(spend, na.rm = TRUE),
    other_state_row_share = mean(other_state, na.rm = TRUE),
    n_orders = length(unique(order_date))
  ) %>%
  as.data.frame()

asin_tot <- items %>%
  group_by(id, `ASIN/ISBN (Product Code)`) %>%
  summarise(asin_spend = sum(spend, na.rm = TRUE), asin_rows = length(spend)) %>%
  as.data.frame()
asin_repeat <- asin_tot %>%
  group_by(id) %>%
  summarise(repeat_asin_spend_share = sum(asin_spend[asin_rows > 1]) / sum(asin_spend)) %>%
  as.data.frame()

cat_tot <- items %>%
  filter(!is.na(Category)) %>%
  group_by(id, Category) %>%
  summarise(cs = sum(spend, na.rm = TRUE)) %>%
  as.data.frame()
cat_conc <- cat_tot %>%
  group_by(id) %>%
  summarise(cat_hhi = sum((cs / sum(cs))^2),
            cat_entropy = -sum((cs / sum(cs)) * log(cs / sum(cs)))) %>%
  as.data.frame()

ord_dates <- unique(items[, c("id", "order_date"), drop = FALSE])
ord_dates <- ord_dates[order(ord_dates$id, ord_dates$order_date), , drop = FALSE]
gap_stats <- ord_dates %>%
  group_by(id) %>%
  summarise(cv_gap = ifelse(length(order_date) > 2,
                            sd(as.numeric(diff(order_date))) / mean(as.numeric(diff(order_date))),
                            NA_real_),
            active_months = length(unique(format(order_date, "%Y-%m")))) %>%
  as.data.frame()

join_by_id <- function(dat, other) {
  idx <- match(dat$id, other$id)
  for (v in setdiff(names(other), "id")) dat[[v]] <- other[[v]][idx]
  dat
}
metrics <- join_by_id(agg, asin_repeat)
metrics <- join_by_id(metrics, cat_conc)
metrics <- join_by_id(metrics, gap_stats)

m <- match(metrics$id, cust[["Survey ResponseID"]])
f <- match(metrics$id, feat$customer_id)
metrics$reported_often <- cust$reported_often[m]
metrics$underestimator <- cust$underestimator[m]
metrics$orders_per_month <- cust$orders_per_month[m]
metrics$solo_account <- cust$solo_account[m]
metrics$solo_household <- cust$solo_household[m]
metrics$factor1 <- feat$factor1[f]
metrics$factor2 <- feat$factor2[f]
metrics$cluster <- clust$cluster[match(metrics$id, clust$customer_id)]
metrics$age <- cust[["Q-demos-age"]][m]
metrics$gender <- cust[["Q-demos-gender"]][m]
metrics$income <- cust[["Q-demos-income"]][m]
metrics$education <- cust[["Q-demos-education"]][m]
metrics$howmany <- cust[["Q-amazon-use-howmany"]][m]
metrics$hh_size <- cust[["Q-amazon-use-hh-size"]][m]
metrics$negative_shock <- cust$negative_shock[m]
metrics$logistical_shock <- cust$logistical_shock[m]
metrics$smoker <- cust$current_smoker[m]
metrics$marijuana <- cust$current_marijuana[m]
metrics$alcohol <- cust$current_alcohol[m]
metrics$diabetes <- ifelse(cust[["Q-personal-diabetes"]][m] == "Yes", 1, 0)
metrics$wheelchair <- ifelse(cust[["Q-personal-wheelchair"]][m] == "Yes", 1, 0)

# Direction of misreporting vs the three actual categories.
b <- ifelse(metrics$orders_per_month < 5, "<5",
            ifelse(metrics$orders_per_month < 10, "5-10", ">10"))
b <- factor(b, levels = c("<5", "5-10", ">10"))
rep_cat <- ifelse(metrics$reported_often == "Less than 5 times per month", "<5",
                  ifelse(metrics$reported_often == "5 - 10 times per month", "5-10", ">10"))
lev <- c("<5", "5-10", ">10")
diff_cat <- as.integer(factor(rep_cat, levels = lev)) - as.integer(b)
metrics$direction <- factor(ifelse(diff_cat == 0, "accurate",
                                   ifelse(diff_cat > 0, "over_report", "under_report")),
                            levels = c("accurate", "over_report", "under_report"))
metrics$reported_mid <- c("<5" = 2.5, "5-10" = 7.5, ">10" = 12.5)[rep_cat]
metrics$log_ratio <- log((metrics$orders_per_month + 0.1) / metrics$reported_mid)

inc_map <- c("Less than $25,000" = 12500, "$25,000 - $49,999" = 37500,
             "$50,000 - $74,999" = 62500, "$75,000 - $99,999" = 87500,
             "$100,000 - $149,999" = 125000, "$150,000 or more" = 175000,
             "Prefer not to say" = NA)
metrics$income_mid <- as.numeric(inc_map[metrics$income])
metrics$spend_income_pct <- 100 * metrics$total_spend / metrics$income_mid
metrics$cat_per_row <- metrics$n_cat / metrics$n_rows
metrics$cat_entropy_per_row <- metrics$cat_entropy / log(metrics$n_rows)

write.csv(metrics, "explore_metrics_2021.csv", row.names = FALSE)

# ---------------------------------------------------------------------------
# 1. Calibration table and direction of bias.
# ---------------------------------------------------------------------------
cat("\n=== 1. Calibration: reported category (rows) vs actual orders/month (cols), % ===\n")
cal_table <- table(Reported = metrics$reported_often, Actual = b)
print(round(100 * cal_table / rowSums(cal_table), 1))
cat("\nDirection of misreporting (% of customers):\n")
dir_table <- table(metrics$direction)
print(round(100 * dir_table / sum(dir_table), 1))
cat("\nMedian actual orders/month by reported category:\n")
print(round(sapply(split(metrics$orders_per_month, metrics$reported_often), median), 2))
cat("Spearman correlation reported midpoint vs actual orders/month:",
    round(cor(metrics$orders_per_month, metrics$reported_mid, method = "spearman"), 3), "\n")
cat("\nDirection by actual orders/month bin (%):\n")
ob <- ifelse(metrics$orders_per_month < 5, "<5",
             ifelse(metrics$orders_per_month < 10, "5-10",
                    ifelse(metrics$orders_per_month < 20, "10-20", "20+")))
ob <- factor(ob, levels = c("<5", "5-10", "10-20", "20+"))
ob_table <- table(ob, metrics$direction)
print(round(100 * ob_table / rowSums(ob_table), 1))

# ---------------------------------------------------------------------------
# 2. Who misreports? Logistic any-misreport + multinomial direction + lm ratio.
# ---------------------------------------------------------------------------
model_dat <- metrics[!is.na(metrics$factor1) & !is.na(metrics$factor2), ]
model_dat$gender2 <- ifelse(model_dat$gender == "Prefer not to say", "Other", model_dat$gender)
for (v in c("howmany", "hh_size", "age", "income", "education", "gender2")) {
  model_dat[[v]] <- factor(model_dat[[v]])
}
model_dat$inaccurate <- ifelse(model_dat$direction == "accurate", 0, 1)

cat("\n=== 2a. Accuracy by number of account users ===\n")
hm_table <- table(model_dat$howmany, model_dat$inaccurate)
print(round(100 * hm_table / rowSums(hm_table), 1))

fit_inacc <- glm(inaccurate ~ howmany + hh_size + age + income + education +
                   gender2 + factor1 + factor2 + negative_shock +
                   logistical_shock + smoker + marijuana + alcohol,
                 data = model_dat, family = binomial)
co <- summary(fit_inacc)$coefficients
cat("\nLogistic inaccurate vs accurate: ORs with p < 0.10\n")
print(round(exp(cbind(OR = co[, 1], confint.default(fit_inacc)))[co[, 4] < 0.10, , drop = FALSE], 3))

cat("\nMultinomial direction (accurate = reference), terms with p < 0.10:\n")
set.seed(123)
mn <- multinom(direction ~ howmany + hh_size + age + income + education +
                 gender2 + factor1 + factor2 + negative_shock + logistical_shock +
                 smoker + marijuana + alcohol,
               data = model_dat, trace = FALSE, maxit = 300)
z <- coef(mn) / summary(mn)$standard.errors
for (out in rownames(coef(mn))) {
  b_m <- coef(mn)[out, ]
  p_m <- 2 * (1 - pnorm(abs(z[out, ])))
  cat("\n--", out, "vs accurate --\n")
  print(round(cbind(RRR = exp(b_m), p = p_m)[p_m < 0.10, , drop = FALSE], 3))
}

fit_ratio <- lm(log_ratio ~ howmany + hh_size + age + income + education +
                  gender2 + factor1 + factor2 + negative_shock +
                  logistical_shock + smoker + marijuana + alcohol,
                data = model_dat)
cat("\nContinuous log ratio lm: R2 =", round(summary(fit_ratio)$r.squared, 3),
    "n =", length(residuals(fit_ratio)), "\n")
co_r <- summary(fit_ratio)$coefficients
print(round(co_r[co_r[, 4] < 0.10, c(1, 4)], 3))

# ---------------------------------------------------------------------------
# 3. Financial exposure, raw and within a tight order-volume window.
# ---------------------------------------------------------------------------
cat("\n=== 3. Financial exposure by direction ===\n")
cat("Median total spend / spend-income% by direction:\n")
print(round(sapply(split(metrics$total_spend, metrics$direction), median), 0))
print(round(sapply(split(metrics$spend_income_pct, metrics$direction),
                  median, na.rm = TRUE), 2))

w <- metrics[metrics$n_orders >= 70 & metrics$n_orders <= 120, ]
cat("\nTight volume window (70-120 orders/year), n by direction:\n")
print(table(w$direction))
cat("Median total spend and spend-income% in window:\n")
print(round(sapply(split(w$total_spend, w$direction), median), 0))
print(round(sapply(split(w$spend_income_pct, w$direction),
                  median, na.rm = TRUE), 2))
w_model <- lm(log(spend_income_pct + 1) ~ log(n_orders) + income + age +
                gender + direction, data = w)
co_w <- summary(w_model)$coefficients
cat("\nSpend-income% model in window (direction terms):\n")
print(round(co_w[rownames(co_w) %in% c("directionover_report", "directionunder_report"), ], 3))

# ---------------------------------------------------------------------------
# 4. Routine vs impulse features, raw and within the same volume window.
# ---------------------------------------------------------------------------
basket_vars <- c("repeat_row_share", "repeat_asin_spend_share", "cat_per_row",
                 "cat_entropy_per_row", "cat_hhi", "bulk_row_share",
                 "gift_card_any", "consumable_spend_share",
                 "other_state_row_share", "cv_gap")
cat("\n=== 4. Basket/routine features raw means by direction ===\n")
raw_tab <- sapply(basket_vars, function(v) {
  sapply(split(metrics[[v]], metrics$direction), mean, na.rm = TRUE)
})
print(round(raw_tab, 3))

cat("\nSame features in the tight volume window (70-120 orders), means:\n")
win_tab <- sapply(basket_vars, function(v) {
  sapply(split(w[[v]], w$direction), mean, na.rm = TRUE)
})
print(round(win_tab, 3))

cat("\nOther-state shipping any: under-report OR controlling log rows + howmany:\n")
metrics$other_any <- as.integer(metrics$other_state_row_share > 0)
g_other <- glm(other_any ~ log(n_rows) + factor(howmany) + direction,
               data = metrics, family = binomial)
co_o <- summary(g_other)$coefficients
print(round(exp(cbind(OR = co_o[, 1], confint.default(g_other)))[
  rownames(co_o) %in% c("directionover_report", "directionunder_report"), , drop = FALSE], 3))

# ---------------------------------------------------------------------------
# 5. Shocks / vulnerabilities as main effects.
# ---------------------------------------------------------------------------
cat("\n=== 5. Main effects of shocks and vulnerabilities ===\n")
shock_formulas <- list(
  orders_per_month = orders_per_month ~ negative_shock + logistical_shock +
    smoker + marijuana + alcohol + diabetes + wheelchair,
  total_spend = total_spend ~ negative_shock + logistical_shock +
    smoker + marijuana + alcohol + diabetes + wheelchair,
  spend_income_pct = spend_income_pct ~ negative_shock + logistical_shock +
    smoker + marijuana + alcohol + diabetes + wheelchair
)
for (out in names(shock_formulas)) {
  fit <- lm(shock_formulas[[out]], data = metrics)
  co_s <- summary(fit)$coefficients
  cat("\n--", out, "R2 =", round(summary(fit)$r.squared, 3), "--\n")
  print(round(co_s[, c(1, 4)], 3))
}

# ---------------------------------------------------------------------------
# 6. 2022 change and respondents without 2021 orders.
# ---------------------------------------------------------------------------
i22 <- match(metrics$id, c2022[["Survey ResponseID"]])
metrics$opm22 <- c2022$orders_per_month[i22]
metrics$delta_opm <- metrics$opm22 - metrics$orders_per_month
cat("\n=== 6a. 2021 -> 2022 median change in orders/month by 2021 shocks ===\n")
print(round(sapply(split(metrics$delta_opm,
                         list(NegativeShock = metrics$negative_shock,
                              LogisticalShock = metrics$logistical_shock)),
                   median, na.rm = TRUE), 2))
cat("By 2021 underestimator:\n")
print(round(sapply(split(metrics$delta_opm, metrics$underestimator),
                   median, na.rm = TRUE), 2))

no21 <- survey[!survey[["Survey ResponseID"]] %in% cust[["Survey ResponseID"]], ]
cat("\n=== 6b. Survey respondents without 2021 orders ===\n")
cat("n =", nrow(no21), "; reported frequency:\n")
print(table(no21[["Q-amazon-use-how-oft"]]))
has22 <- no21[["Survey ResponseID"]] %in% c2022[["Survey ResponseID"]]
cat("with 2022 purchases:", sum(has22), "of", nrow(no21), "\n")
print(table(no21[["Q-amazon-use-how-oft"]][has22]))

# ---------------------------------------------------------------------------
# Figures.
# ---------------------------------------------------------------------------
p_cal <- ggplot(metrics, aes(x = reported_often, y = orders_per_month)) +
  geom_boxplot(na.rm = TRUE) +
  labs(x = "Self-reported frequency", y = "Actual orders per month",
       title = "Self-reported frequency vs actual order rate (2021)") +
  theme_minimal()
png("report/figures/explore_calibration_2021.png", width = 800, height = 500)
print(p_cal)
dev.off()

acc_table <- table(howmany = model_dat$howmany, inaccurate = model_dat$inaccurate)
acc_hm <- as.data.frame(acc_table / rowSums(acc_table))
names(acc_hm) <- c("howmany", "inaccurate", "share")
acc_hm$inaccurate <- factor(acc_hm$inaccurate, levels = c(0, 1),
                            labels = c("Accurate", "Inaccurate"))
p_acc <- ggplot(acc_hm, aes(x = howmany, y = share, colour = inaccurate)) +
  geom_point(size = 3) +
  labs(x = "People using the Amazon account", y = "Share of customers",
       colour = "Self-report", title = "Self-report accuracy by account sharing") +
  theme_minimal()
png("report/figures/explore_accuracy_sharing_2021.png", width = 800, height = 500)
print(p_acc)
dev.off()

cat("\nOutputs: explore_metrics_2021.csv; report/figures/explore_*_2021.png\n")
