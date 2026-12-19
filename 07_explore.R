#!/usr/bin/env Rscript
# Part II (exploratory, not in the original proposal) — Stage 07: calibration and
# reporting bias. Exploratory; does not replace stages 02-05.
# Purpose: compare reported vs actual order-rate categories (direction of
# misreporting), model who misreports, and check financial exposure and routine
# buying, raw and within a tight order-volume window.
#
# Usage: Rscript 07_explore.R
# Needs local outputs of 01 for 2021 and 2022, 02-03 for 2021, plus the raw
# amazon_2021.csv, amazon_2022.csv and survey.csv.
#
# Scope note: outside the labs: `as.Date`/`format`, `match` (lookups), `grepl` and
# `state.name`/`state.abb` (state recodes), `cor(method = "spearman")`,
# `confint.default`/`pnorm` (model summaries), `multinom(maxit = 300)`,
# `dir.create`/`png`/`dev.off`, `write.csv`. `ggplot2` is in the lab scope and is
# required for all pipeline figures (D032).

suppressPackageStartupMessages({
  library(dplyr)
  library(ggplot2)
  library(nnet)
})

options(stringsAsFactors = FALSE)
dir.create("report/figures", showWarnings = FALSE, recursive = TRUE)

# ---- Inputs ----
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

# ---- Per-customer transaction metrics (2021 item file) ----
items$price <- as.numeric(items[["Purchase Price Per Unit"]])
items$qty <- as.numeric(items$Quantity)
items$spend <- items$price * items$qty
items$order_date <- as.Date(items[["Order Date"]])
if (anyNA(items$spend) || anyNA(items$order_date)) {
  stop("unparseable price, quantity or order date in amazon_2021.csv")
}
items$Category[items$Category == ""] <- NA_character_
items$asin <- items[["ASIN/ISBN (Product Code)"]]
names(items)[names(items) == "Survey ResponseID"] <- "id"

home_key <- c(state.name, "District of Columbia")
home_val <- c(state.abb, "DC")
home_state <- home_val[match(cust[["Q-demos-state"]], home_key)]
names(home_state) <- cust[["Survey ResponseID"]]
items$home_state <- as.character(home_state[items$id])
shipping_state <- items[["Shipping Address State"]]
# Other-state shipping; blank or missing state stays NA (D017).
items$other_state <- ifelse(
  is.na(items$home_state) | is.na(shipping_state) | shipping_state == "",
  NA,
  shipping_state != items$home_state
)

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
    n_asin = length(unique(asin[!is.na(asin) & asin != ""])),
    n_cat = length(unique(Category[!is.na(Category)])),
    repeat_row_share = if (sum(!is.na(asin) & asin != "") == 0) NA_real_ else
      1 - length(unique(asin[!is.na(asin) & asin != ""])) / sum(!is.na(asin) & asin != ""),
    bulk_row_share = mean(is_bulk, na.rm = TRUE),
    gift_card_any = as.integer(sum(is_gift_card) > 0),
    gift_card_spend_share = sum(spend[is_gift_card], na.rm = TRUE) / sum(spend, na.rm = TRUE),
    consumable_spend_share = sum(spend[consumable], na.rm = TRUE) / sum(spend, na.rm = TRUE),
    other_state_row_share = if (all(is.na(other_state))) NA_real_ else
      mean(other_state, na.rm = TRUE),
    n_orders = length(unique(order_date))
  ) %>%
  as.data.frame()

asin_tot <- items %>%
  filter(!is.na(asin) & asin != "") %>%
  group_by(id, asin) %>%
  summarise(asin_spend = sum(spend, na.rm = TRUE), asin_rows = length(spend)) %>%
  as.data.frame()
asin_repeat <- asin_tot %>%
  group_by(id) %>%
  summarise(repeat_asin_spend_share = sum(asin_spend[asin_rows > 1]) / sum(asin_spend)) %>%
  as.data.frame()
rm(asin_tot)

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
rm(cat_tot)

ord_dates <- unique(items[, c("id", "order_date"), drop = FALSE])
ord_dates <- ord_dates[order(ord_dates$id, ord_dates$order_date), , drop = FALSE]
gap_stats <- ord_dates %>%
  group_by(id) %>%
  summarise(cv_gap = ifelse(length(order_date) > 2,
                            sd(as.numeric(diff(order_date))) / mean(as.numeric(diff(order_date))),
                            NA_real_),
            active_months = length(unique(format(order_date, "%Y-%m")))) %>%
  as.data.frame()
rm(ord_dates)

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
if (anyNA(m)) stop("explore metrics: ids missing from customers_2021.csv")
if (anyNA(f)) stop("explore metrics: ids missing from features_2021.csv")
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
diabetes <- cust[["Q-personal-diabetes"]][m]
wheelchair <- cust[["Q-personal-wheelchair"]][m]
metrics$diabetes <- ifelse(diabetes == "Yes", 1L,
                           ifelse(diabetes == "No", 0L, NA_integer_))
metrics$wheelchair <- ifelse(wheelchair == "Yes", 1L,
                             ifelse(wheelchair == "No", 0L, NA_integer_))

# ---- Direction of misreporting vs the three actual categories ----
# Actual bin: <5, 5-10 (includes exactly 10), >10 (D011/D017).
b <- ifelse(metrics$orders_per_month < 5, "<5",
            ifelse(metrics$orders_per_month <= 10, "5-10", ">10"))
b <- factor(b, levels = c("<5", "5-10", ">10"))
rep_map <- c("Less than 5 times per month" = "<5",
             "5 - 10 times per month" = "5-10",
             "More than 10 times per month" = ">10")
if (!all(is.na(metrics$reported_often) | metrics$reported_often %in% names(rep_map))) {
  stop("Unexpected answer(s) in Q-amazon-use-how-oft in customers_2021.csv")
}
rep_cat <- rep_map[metrics$reported_often]
lev <- c("<5", "5-10", ">10")
diff_cat <- as.integer(factor(rep_cat, levels = lev)) - as.integer(b)
dir_ok <- !is.na(diff_cat)
metrics$direction <- factor(NA, levels = c("accurate", "over_report", "under_report"))
metrics$direction[dir_ok] <-
  ifelse(diff_cat[dir_ok] == 0, "accurate",
         ifelse(diff_cat[dir_ok] > 0, "over_report", "under_report"))
metrics$reported_mid <- c("<5" = 2.5, "5-10" = 7.5, ">10" = 12.5)[rep_cat]
metrics$log_ratio <- log((metrics$orders_per_month + 0.1) / metrics$reported_mid)

inc_map <- c("Less than $25,000" = 12500, "$25,000 - $49,999" = 37500,
             "$50,000 - $74,999" = 62500, "$75,000 - $99,999" = 87500,
             "$100,000 - $149,999" = 125000, "$150,000 or more" = 175000,
             "Prefer not to say" = NA)
metrics$income_mid <- as.numeric(inc_map[metrics$income])
metrics$spend_income_pct <- 100 * metrics$total_spend / metrics$income_mid
metrics$cat_per_row <- metrics$n_cat / metrics$n_rows
# Single known category -> entropy per row 0; missing category stays NA.
metrics$cat_entropy_per_row <- ifelse(
  is.na(metrics$cat_entropy), NA_real_,
  ifelse(metrics$n_rows > 1, metrics$cat_entropy / log(metrics$n_rows), 0))

# Counts cited in the reports.
blank_ship <- is.na(shipping_state) | shipping_state == ""
gift_rows <- !is.na(items$Category) & grepl("GIFT", items$Category, ignore.case = TRUE)
cat("\n2021 item rows with blank shipping state:", sum(blank_ship),
    "(", paste0(round(100 * mean(blank_ship), 1), "% of rows); customers:"),
    length(unique(items$id[blank_ship])), "\n")
cat("Gift rows (Category contains GIFT):", sum(gift_rows),
    "; blank shipping among them:", sum(gift_rows & blank_ship), "\n")

rm(items)

# ---- 1. Calibration table and direction of bias ----
cat("\n=== 1. Calibration: reported category (rows) vs actual orders/month (cols), % ===\n")
cal_table <- table(Reported = metrics$reported_often, Actual = b)
print(round(100 * cal_table / rowSums(cal_table), 1))
cat("\nDirection of misreporting (% of customers):\n")
dir_table <- table(metrics$direction)
print(round(100 * dir_table / sum(dir_table), 1))
cat("\nMedian actual orders/month by reported category:\n")
print(round(sapply(split(metrics$orders_per_month, metrics$reported_often), median), 2))
mid_map <- c("Less than 5 times per month" = 2.5,
             "5 - 10 times per month" = 7.5,
             "More than 10 times per month" = 12.5)
reported_mid_all <- as.numeric(mid_map[metrics$reported_often])
cat("Underestimator prevalence using reported midpoints:",
    round(100 * mean(metrics$orders_per_month > reported_mid_all), 1), "%\n")
cat("Spearman correlation reported midpoint vs actual orders/month:",
    round(cor(metrics$orders_per_month, metrics$reported_mid, method = "spearman"), 3), "\n")
cat("\nDirection by actual orders/month bin (%):\n")
ob <- ifelse(metrics$orders_per_month < 5, "<5",
             ifelse(metrics$orders_per_month <= 10, "5-10",
                    ifelse(metrics$orders_per_month < 20, "10-20", "20+")))
ob <- factor(ob, levels = c("<5", "5-10", "10-20", "20+"))
ob_table <- table(ob, metrics$direction)
print(round(100 * ob_table / rowSums(ob_table), 1))

# ---- 2. Who misreports? Logistic + multinomial + linear log-ratio ----
model_dat <- metrics[!is.na(metrics$factor1) & !is.na(metrics$factor2), ]
model_dat$gender2 <- ifelse(model_dat$gender == "Prefer not to say", "Other", model_dat$gender)
for (v in c("howmany", "hh_size", "age", "education", "gender2")) {
  model_dat[[v]] <- factor(model_dat[[v]])
}
# Explicit income levels: "$150,000 or more" is the reference (factor() would
# otherwise sort alphabetically and use "$100,000 - $149,999").
model_dat$income <- factor(model_dat$income,
                           levels = c("$150,000 or more", "$100,000 - $149,999",
                                      "$75,000 - $99,999", "$50,000 - $74,999",
                                      "$25,000 - $49,999", "Less than $25,000",
                                      "Prefer not to say"))
model_vars <- c("factor1", "factor2", "howmany", "hh_size", "age", "income",
                "education", "gender2", "negative_shock", "logistical_shock",
                "smoker", "marijuana", "alcohol")
complete_row <- rep(TRUE, nrow(model_dat))
for (v in model_vars) complete_row <- complete_row & !is.na(model_dat[[v]])
model_dat <- model_dat[complete_row, , drop = FALSE]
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

# Stratified 75/25 test split for the any-misreport model (same seed as Part I).
auc_manual_07 <- function(actual, prob) {
  n_pos <- sum(actual == 1)
  n_neg <- sum(actual == 0)
  if (n_pos == 0 || n_neg == 0) return(NA_real_)
  thresholds <- sort(unique(c(0, prob, 1)))
  tpr <- fpr <- numeric(length(thresholds))
  for (i in seq_along(thresholds)) {
    pred <- prob >= thresholds[i]
    tpr[i] <- mean(pred[actual == 1])
    fpr[i] <- mean(pred[actual == 0])
  }
  ord <- order(fpr, tpr)
  sum(diff(fpr[ord]) * (head(tpr[ord], -1) + tail(tpr[ord], -1)) / 2)
}
set.seed(16487)
train_inacc <- unlist(lapply(split(seq_len(nrow(model_dat)), model_dat$inaccurate),
                             function(ind) sample(ind, size = floor(0.75 * length(ind)))))
train_inacc_dat <- model_dat[train_inacc, ]
test_inacc_dat <- model_dat[-train_inacc, ]
fit_inacc_test <- glm(inaccurate ~ howmany + hh_size + age + income + education +
                        gender2 + factor1 + factor2 + negative_shock +
                        logistical_shock + smoker + marijuana + alcohol,
                      data = train_inacc_dat, family = binomial)
prob_inacc <- predict(fit_inacc_test, newdata = test_inacc_dat, type = "response")
cat("\nAny-misreport test split: n test =", nrow(test_inacc_dat),
    ", prevalence =", round(100 * mean(test_inacc_dat$inaccurate), 1),
    "%, AUC =", round(auc_manual_07(test_inacc_dat$inaccurate, prob_inacc), 3), "\n")

cat("\nMultinomial direction (accurate = reference), terms with p < 0.10:\n")
set.seed(123)
mn <- multinom(direction ~ howmany + hh_size + age + income + education +
                 gender2 + factor1 + factor2 + negative_shock + logistical_shock +
                 smoker + marijuana + alcohol,
               data = model_dat, trace = FALSE, maxit = 300)
if (is.null(mn$convergence) || mn$convergence != 0) {
  stop("Multinomial direction model did not converge (convergence code ",
       if (is.null(mn$convergence)) "NULL" else mn$convergence, ")")
}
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

# ---- 3. Financial exposure, raw and in a tight volume window ----
cat("\n=== 3. Financial exposure by direction ===\n")
cat("Median total spend / spend-income% by direction:\n")
print(round(sapply(split(metrics$total_spend, metrics$direction), median), 0))
print(round(sapply(split(metrics$spend_income_pct, metrics$direction),
                  median, na.rm = TRUE), 2))

# Tight window: compare customers with a similar order count (70-120/year).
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
cat("\nSpend-income% model in window (n =", length(residuals(w_model)), "; direction terms):\n")
print(round(co_w[rownames(co_w) %in% c("directionover_report", "directionunder_report"), ], 3))

# ---- 4. Routine vs impulse features, raw and in the volume window ----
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
cat("n =", length(residuals(g_other)), "\n")
print(round(exp(cbind(OR = co_o[, 1], confint.default(g_other)))[
  rownames(co_o) %in% c("directionover_report", "directionunder_report"), , drop = FALSE], 3))

# ---- 5. Shocks / vulnerabilities as main effects ----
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
  cat("\n--", out, "R2 =", round(summary(fit)$r.squared, 3),
      "n =", length(residuals(fit)), "--\n")
  print(round(co_s[, c(1, 4)], 3))
}

# ---- 6. 2022 change and respondents without 2021 orders ----
i22 <- match(metrics$id, c2022[["Survey ResponseID"]])
metrics$opm22 <- c2022$orders_per_month[i22]
# A 2021 customer with no row in customers_2022 has zero 2022 orders (D017).
metrics$opm22[is.na(i22)] <- 0
metrics$delta_opm <- metrics$opm22 - metrics$orders_per_month
items22 <- read.csv("amazon_2022.csv", check.names = FALSE)
items22$price <- as.numeric(items22[["Purchase Price Per Unit"]])
items22$qty <- as.numeric(items22$Quantity)
items22$spend <- items22$price * items22$qty
spend22_by_id <- sapply(split(items22$spend, items22[["Survey ResponseID"]]),
                        sum, na.rm = TRUE)
metrics$spend22 <- as.numeric(spend22_by_id[metrics$id])
no_2022_rows <- is.na(metrics$spend22)
# No 2022 purchase rows means zero 2022 spend (D017).
metrics$spend22[no_2022_rows] <- 0
cat("2021 customers with no 2022 purchase rows:", sum(no_2022_rows), "\n")
metrics$delta_spend <- metrics$spend22 - metrics$total_spend
rm(items22)
write.csv(metrics, "explore_metrics_2021.csv", row.names = FALSE)
cat("\n=== 6a. 2021 -> 2022 median change in orders/month by 2021 shocks ===\n")
print(round(sapply(split(metrics$delta_opm,
                         list(NegativeShock = metrics$negative_shock,
                              LogisticalShock = metrics$logistical_shock)),
                   median, na.rm = TRUE), 2))
cat("Median per-customer relative change (%) by negative shock:\n")
rel_change <- metrics$delta_opm / metrics$orders_per_month
print(round(100 * sapply(split(rel_change, metrics$negative_shock),
                          median, na.rm = TRUE), 1))
cat("By 2021 under-reporter (direction == under_report):\n")
print(round(sapply(split(metrics$delta_opm, metrics$direction == "under_report"),
                   median, na.rm = TRUE), 2))
cat("Median 2021 -> 2022 spend change by negative shock:\n")
print(round(sapply(split(metrics$delta_spend, metrics$negative_shock),
                   median, na.rm = TRUE), 0))

no21 <- survey[!survey[["Survey ResponseID"]] %in% cust[["Survey ResponseID"]], ]
cat("\n=== 6b. Survey respondents without 2021 orders ===\n")
cat("n =", nrow(no21), "; reported frequency:\n")
print(table(no21[["Q-amazon-use-how-oft"]]))
has22 <- no21[["Survey ResponseID"]] %in% c2022[["Survey ResponseID"]]
cat("with 2022 purchases:", sum(has22), "of", nrow(no21), "\n")
print(table(no21[["Q-amazon-use-how-oft"]][has22]))
if (sum(has22) > 0) {
  opm22_no21 <- c2022$orders_per_month[match(no21[["Survey ResponseID"]][has22],
                                              c2022[["Survey ResponseID"]])]
  cat("median 2022 orders/month among those with 2022 purchases:",
      round(median(opm22_no21, na.rm = TRUE), 2), "\n")
}

# ---- Figures ----
# Survey-order factor for the calibration plot (after the CSV write above).
metrics$reported_often <- factor(
  metrics$reported_often,
  levels = c("Less than 5 times per month", "5 - 10 times per month",
             "More than 10 times per month"))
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
