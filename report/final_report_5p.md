---
title: "Why do actual and self-reported Amazon order frequencies differ?"
subtitle: "A statistical learning study of calibration, account sharing and spending behaviour — condensed report"
date: "December 2026"
---

# Summary

This report studies why Amazon customers' self-reported order frequency differs
from their actual order frequency, using survey responses and transaction
records. The analysis year is **2021** (4,862 customers, 202,424 orders, 467,870
item rows); **2022** (4,868 customers, 194,308 orders) is used only as an
order-rate robustness check. **Part I** implements the original proposal:
account sharing is the strongest correlate of underestimating order frequency
(odds ratios 2.34–4.35), while the "unmonitored/impulsive buying" hypothesis is
only partially supported. Out-of-sample classification is modest (test AUC
0.67–0.68), and underestimators do not spend more per order. **Part II**, an
exploratory reframing, shows that miscalibration is common in both directions:
70.6% of customers are accurate, 21.0% over-report and 8.4% under-report.
Over-reporting, not underestimation, is the dominant error. Account sharing
predicts misreporting in both directions, and the raw spending gap between
under-reporters and accurate reporters is almost entirely explained by order
volume.

# 1. Data and methods

The survey has 5,027 respondents; the purchase table has 1,850,717 item rows
over the full history. Each customer is restricted to one calendar year. An
**order** is one distinct `Order Date` for a customer; `orders_per_month` is the
number of orders divided by 12. The survey's three-category frequency question
is converted using the **upper bound** of the reported range ("Less than 5"
$\to$ 5, "5–10" $\to$ 10); the open "More than 10" group cannot underestimate
and is excluded. A customer is an **underestimator** when `orders_per_month`
exceeds that bound: in 2021, 393 of 4,490 defined customers (8.8%; 8.1% of all
2021 customers) are underestimators. Subsets are the full sample, solo-account customers (3,409)
and solo-account + solo-household customers (1,045). Life changes are split
into negative shocks (job loss, divorce) and logistical changes (moving, birth,
pregnancy); substance use is current use.

Six per-order features avoid mechanical growth with order volume: spend per
order, items per order, distinct categories per order, mean item price, price
SD and share of items under \$15. Maximum-likelihood factor analysis on the
standardised features (varimax rotation) yields two factors explaining 77.5% of
variance: **Factor1 = price level/high-ticket buying** and **Factor2 = basket
size/variety**. K-means on the same features selects K = 3 (silhouette 0.477;
4,777 complete-feature customers). Classification uses a stratified 75/25
train/test split (`set.seed(16487)`) to compare logistic baseline, extended
logistic, pruned decision tree and random forest models. Spending models
regress spend per order and an "overspending" residual (from a weak
expected-spend model, adjusted R² = 0.005) on underestimation, life changes,
demographics and interactions. Part I is confirmatory; Part II is explicitly
exploratory, comparing reported and actual frequency categories and controlling
for order volume.

# 2. Part I — the original proposal

## 2.1 Buying styles and classification

The three-cluster solution separates a high-variety cheap profile (Cluster 1),
a high-ticket profile (Cluster 2) and a mass small low-ticket profile (Cluster
3):

| Feature | Cluster 1: high-variety cheap (n = 522) | Cluster 2: high-ticket (n = 258) | Cluster 3: small low-ticket (n = 3,997) |
|:-------------------------|------:|------:|------:|
| Spend per order (\$)      | 86.64 | 145.96 | 47.81 |
| Items per order           | 4.72 | 1.99 | 1.95 |
| Categories per order      | 3.67 | 1.68 | 1.67 |
| Average item price (\$)   | 18.54 | 73.91 | 23.86 |
| SD item price (\$)        | 25.61 | 141.60 | 28.70 |
| Cheap item share (<\$15)  | 0.63 | 0.30 | 0.50 |
| Underestimator share      | 9.5% | **1.6%** | 9.3% |

Underestimator shares are 9.5%, **1.6%** and 9.3%, a pattern that holds in the
full and solo subsets (solo account: 6.4%, 1.5% and 6.7%; solo account +
household: 8.6%, 1.3% and 6.0%). Underestimators are therefore not concentrated
in a distinct fragmented cheap cluster; they are strongly depleted in the
premium cluster. The factor solution underlying these profiles loads price
level on Factor1 and basket size on Factor2:

| Feature | Factor1: price level | Factor2: basket size/variety |
|:-------------------------|------:|------:|
| `avg_spend_per_order`     | 0.797 | 0.421 |
| `items_per_order`         | -0.052 | 0.988 |
| `categories_per_order`    | -0.058 | 0.957 |
| `avg_item_price`          | 0.986 | -0.120 |
| `sd_item_price`           | 0.803 | -0.037 |
| `pct_cheap_items`         | -0.490 | 0.256 |
| Variance explained        | 41.6% | 35.8% |

Account sharing is the strongest and most consistent predictor of
underestimating: relative to one user, odds ratios are 2.34 [1.75, 3.11] for 2
users, 3.03 [1.81, 4.89] for 3 and 4.35 [2.18, 8.22] for 4+. Household size
adds nothing once sharing is included; age 65+ also raises the odds (OR 5.36
[2.51, 11.41] vs 18–24). Among hypothesis-2 variables, only Factor1 is clearly
associated (OR 0.67 [0.53, 0.83], i.e. lower Factor1, the cheaper price level,
corresponds to higher underestimation); negative shocks, substance use and
Factor2 show no clear association. Adding these variables improves test AUC
only from 0.670 to 0.684, and random forest reaches 0.683:

| Method (threshold 0.5) | Accuracy | Sensitivity | Specificity | Test AUC |
|:------------------------|---------:|------------:|------------:|---------:|
| Logistic baseline  | 0.910 | 0.000 | 1.000 | 0.670 |
| Logistic extended  | 0.910 | 0.000 | 1.000 | 0.684 |
| Decision tree      | 0.910 | 0.000 | 1.000 | 0.500 |
| Random forest      | 0.909 | 0.010 | 0.998 | 0.683 |

Because only ~9% of customers are underestimators, a 0.5 threshold predicts
almost no positives. At lower thresholds the extended logistic model trades
specificity for sensitivity: at 0.1, sensitivity is 0.606, specificity 0.716
and accuracy 0.706; at 0.2, sensitivity 0.141, specificity 0.949 and accuracy
0.877; at 0.3, sensitivity 0.030 and specificity 0.994. The model is useful for
ranking, but not a strong classifier. The 1-SE rule prunes the decision tree to
a single root (no splits, AUC = 0.500). In the solo-account subset (n = 782
test, 46 positives), the extended model's test AUC falls to 0.587, essentially
no discriminative power. Random forest importance ranks Factor1 and Factor2
highest by Gini and account sharing highest by mean decrease in accuracy.

![ROC curves on the 2021 test set.](figures/roc_2021.png){width=38%}

## 2.2 Spending and life shocks

The "overspending" outcome is the residual of spend per order after regressing
it on income, household size, account sharing and self-reported frequency.
That expected-spend model fits weakly (adjusted R² = 0.005), so overspending
mostly captures unexplained variation in spend per order. In the full sample,
being an underestimator is associated with spending **less per order** (OLS
coefficient −\$5.49 [−10.78, −0.21], p = 0.042) and with lower overspending
(−\$5.39 [−10.61, −0.17], p = 0.043). The hypothesis that negative shocks push
underestimators to overspend is not supported: interaction terms are small and
imprecise (`underest_neg` +3.00 [−10.82, 16.83], p = 0.67; `underest_logist`
−2.82 [−13.77, 8.13], p = 0.61), and the critical cells are tiny (47
underestimators with a negative shock in the full sample, 24 in the
solo-account subset and only 6 in the solo-account + solo-household subset).
Logistical changes are associated with a modest increase in spend per order
(+\$3.29 [0.21, 6.37], p = 0.036), while negative shocks are only marginal
(+\$4.00 [−0.06, 8.05], p = 0.053). In the solo-account subset the focal
underestimator coefficient is −\$8.23 [−15.79, −0.67], p = 0.033; in the
smallest solo-household subset it is −\$5.71 [−20.10, 8.68], p = 0.44.

## 2.3 The 2022 check and the limits of the binary framing

In 2022, underestimator prevalence falls from 8.8% to 6.5% and order rates are
slightly lower (the last two columns are underestimator prevalence within the
solo-account and solo-account + solo-household subsets):

| Year | Customers | Orders | Mean orders/month | Median orders/month | Underestimators / defined | Solo account underest. % | Solo acct+hh underest. % |
|:----|------:|------:|------:|------:|------:|------:|------:|
| 2021 | 4,862 | 202,424 | 3.47 | 2.42 | 393 / 4,490 (8.8%) | 6.2% | 5.9% |
| 2022 | 4,868 | 194,308 | 3.33 | 2.25 | 294 / 4,491 (6.5%) | 4.4% | 4.7% |

Only order rates and underestimator prevalence are checked for 2022; the models
are not re-estimated on 2022, so the 2021 association directions are not
re-tested and survey timing remains unknown (D007).

Among 4,760 customers present in both years, status is moderately persistent:

| 2021 / 2022 | Underestimator = 0 | Underestimator = 1 |
|:------------------|------:|------:|
| Underestimator = 0 | 3,918 | 79 |
| Underestimator = 1 | 178 | 215 |

The binary label is a **rare tail** whose prevalence depends on the cutoff:
an alternative comparison of the actual rate with the midpoint of each
reported range gives about 26%. The survey asks about "using Amazon", not
specifically placing orders, and shock-interaction cells are underpowered.
Part II therefore asks broader, better-identified questions.

# 3. Part II — exploratory reframing

## 3.1 Direction of misreporting

Comparing reported and actual frequency categories for all 4,862 customers:
**70.6% are accurate, 21.0% over-report and 8.4% under-report**.

| Reported \ Actual | <5/month | 5–10/month | >10/month |
|:-----------------------|------:|------:|------:|
| Less than 5 (n = 3,107) | 91.1% | 8.0% | 0.9% |
| 5–10 (n = 1,383)      | 56.5% | 34.2% | 9.3% |
| More than 10 (n = 372) | 25.0% | 40.1% | 34.9% |

Accuracy falls steeply with actual volume: 76.4% among customers with fewer
than 5 orders/month, 54.4% at 5–10, 45.2% at 10–20 and 40.0% at 20+ (Spearman
correlation with the reported midpoint = 0.56).

```{=latex}
\begin{center}
\includegraphics[width=0.44\textwidth]{figures/explore_calibration_2021.png}\\[2pt]
\small Figure 2: Self-reported frequency versus actual monthly order rate.
\end{center}
```

## 3.2 Who misreports?

Accuracy by number of Amazon-account users is **76.0%** for one user, **58.8%**
for 2, **52.1%** for 3 and **48.9%** for 4+. In a logistic model for *any*
misreporting, odds ratios are 2.09 [1.79, 2.43] for 2 users, 2.83 [2.16, 3.72]
for 3 and 3.20 [2.23, 4.59] for 4+ versus 1, controlling demographics, shocks,
substance use and factor scores. A multinomial model shows sharing raises both
over-reporting (RRR 1.93, 2.39 and 2.88 for 2, 3 and 4+ users) and
under-reporting (RRR 2.57, 4.31 and 4.27). Relative to the \$150,000+ reference,
income below \$100,000 has lower error odds in both directions: over-report RRR
0.51–0.71 and under-report RRR 0.57–0.70 (all p < 0.05 except \$50,000–\$74,999,
p = 0.094), while \$100,000–\$149,999 is not significant (0.88, p = 0.38; 1.06,
p = 0.79). In the multinomial model older age raises under-reporting (RRR 3.54
for 65+ vs 18–24) and higher Factor1 lowers it (under-report RRR 0.70); in the
any-misreport model higher Factor1 reduces misreporting (OR 0.90 [0.83, 0.98]).
A continuous log-ratio model has R² = 0.093, with sharing and age the strongest
terms. On a stratified 75/25 test split (n = 1,195; prevalence 29.9%), the
"any misreport vs accurate" model reaches **test AUC 0.638**, similar to or
slightly below the rare binary models (0.67–0.68).

```{=latex}
\begin{center}
\includegraphics[width=0.44\textwidth]{figures/explore_accuracy_sharing_2021.png}\\[2pt]
\small Figure 3: Self-report accuracy by number of Amazon-account users.
\end{center}
```

## 3.3 Spending, routine buying and life shocks

Raw medians by reporting direction suggest a large financial gap:

| Metric | Accurate | Over-report | Under-report |
|:--------------------------|------:|------:|------:|
| Actual orders/month      | 1.67 | 3.33 | 7.96 |
| Total spend 2021 (\$)    | 1,014 | 1,956 | 4,660 |
| Spend as % of income     | 1.89% | 2.75% | 6.94% |

But this is mostly **order volume**. Within a tight window of 70–120
orders/year (n = 627: 335 accurate, 130 over, 162 under), median total spend is
\$4,241 / \$4,541 / \$4,053 and median spend-income share is 5.02% / 5.00% /
6.60%. Regressing log(spend-income share + 1) on log(orders) and controls gives
direction terms of +0.007 (p = 0.81) for over-reporting and +0.020 (p = 0.48)
for under-reporting: self-report error adds no spending beyond the extra
orders.

Similarly, the raw "routine/subscription buying" pattern of under-reporters
(repeat ASIN share 14.8% vs 7.5%, category concentration 0.046 vs 0.165,
gift-card use 45.8% vs 25.8%) largely disappears within the same volume window:

| Feature (70–120 orders/year) | Accurate | Over-report | Under-report |
|:------------------------------|------:|------:|------:|
| Repeat-row share              | 0.131 | 0.134 | 0.157 |
| Repeat-ASIN spend share       | 0.171 | 0.174 | 0.189 |
| Distinct categories per row   | 0.513 | 0.510 | 0.505 |
| Category entropy per row      | 0.744 | 0.739 | 0.727 |
| Category HHI                  | 0.043 | 0.047 | 0.054 |
| Bulk (quantity > 1) row share | 0.051 | 0.053 | 0.051 |
| Any gift-card purchase        | 0.439 | 0.477 | 0.407 |
| Consumable spend share        | 0.140 | 0.139 | 0.135 |
| Order-gap CV                  | 0.957 | 0.955 | 0.977 |
| Other-state shipping rows     | 0.062 | 0.081 | 0.062 |

Residual differences are small: under-reporters have slightly more repeat
items and somewhat lower category diversity. Treating missing shipping states
(`""`) as missing, other-state shipping does not distinguish under-reporters
from accurate reporters (0.062 vs 0.062 in the window; OR 1.10 [0.87, 1.38]).
Caveat: about 4.8% of 2021 item rows have a blank shipping state, mostly gift
cards and gift wraps plus downloadable games and e-books, so dropping them
assumes these hidden-shipping orders are unrelated to reporting error.
Main-effect models explain almost nothing (orders/month R² = 0.003, total spend
R² = 0.003, spend-income share R² = 0.014; n = 4,843 for the first two and
4,771 for spend-income share). Negative life shocks have no main effect on
orders/month (−0.03, p = 0.83) or total spend (+\$160, p = 0.19), but are
associated with higher spend-income share (+1.64 percentage points,
p < 0.001); logistical changes are null. Spend-income share is also higher for
wheelchair users (+3.06 points, p < 0.001), diabetes (+0.68, p = 0.056) and
marijuana use (+0.75, p = 0.009), and lower for alcohol (−0.85, p < 0.001);
these are observational, small-R² associations, not causal effects. Between 2021 and 2022, median change in
orders/month is −0.08 for both no-shock and negative-shock customers (relative
−3.7% vs −6.9%), while 2021 under-reporters show −1.75 orders/month (mean
reversion) against −0.08 for the rest; median spend change is −\$124 vs −\$28.
Customers with no 2022 purchases count as 0 orders and \$0 spend. A further 165 survey
respondents have no 2021 orders and are currently absent from the 2021
customer file (132 report <5/month, 24 report 5–10, 9 report >10; 108 have 2022
purchases, median 0.33 orders/month); including them as zeros would strengthen
the over-reporting tail.

# 4. Conclusions and limitations

1. **The original hypotheses are not equally supported.** Account sharing is a
   robust correlate of underestimating (OR 2.34–4.35), while the
   unmonitored/impulsive-buying hypothesis receives only partial support
   (lower Factor1 price-level scores and lower spend per order, but weak
   out-of-sample classification and no overspending).
2. **Calibration is a more useful outcome than a rare binary label.** The
   dominant error is over-reporting at low order volumes; under-reporting is
   concentrated among very heavy buyers. The `underestimator` label captures
   only the smaller tail.
3. **Account sharing matters in both directions.** It predicts any misreporting
   (OR 2.09–3.20) and raises both over- and under-reporting; this is consistent
   with respondents not observing orders placed by other account users, though
   the data are observational.
4. **Financial exposure is mostly order volume.** The raw spend and
   spend-income gaps disappear once the number of orders is held fixed; the
   project finds no robust evidence of additional overspending beyond buying
   more often.
5. **Routine versus impulse buying is not identified by these features.** Raw
   differences in repeat purchases and gift cards are largely volume artefacts,
   and no other-state shipping association survives once missing states are
   treated as missing.
6. **Measurement recommendations.** Future surveys should ask for a numeric or
   continuous order frequency rather than three coarse categories, separate
   "using Amazon" from "placing orders", and timestamp responses relative to
   the transaction window.

**Limitations.** Observational data, so no causal claims. The survey has no
response timestamp (2021 answers assumed to describe 2021); orders are
identified by date only; 85 single-item customers lack a price SD and are
excluded from factor-analysis and clustering (not from the spend-per-order
regressions); the volume window is a design choice; small cells (especially
solo-household shock cells) are indicative only; and 2022 recomputes rates
only. For privacy, cells with fewer than about 10 respondents are not
interpreted (microdata are not published).

**Reproducibility.** The numbered scripts reproduce both parts: `Rscript
run_all.R` (`01`-`05` for 2021, `01` for 2022, then `06`) and `Rscript
07_explore.R` (Part II, needs `survey.csv` and the 01-03 outputs); seeds are
`set.seed(16487)`, `124` and `123`. Full tables are in `report/report.pdf`.
