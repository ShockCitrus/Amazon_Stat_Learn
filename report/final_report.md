---
title: "Why do actual and self-reported Amazon order frequencies differ?"
subtitle: "A statistical learning study of calibration, account sharing and spending behaviour"
date: "Final report — December 2026"
---

# Executive summary

This report uses the Amazon purchase survey and transaction data to study why
customers' self-reported Amazon order frequency differs from their actual order
frequency. The analysis is based on **2021** transactions (4,862 customers,
202,424 orders) and uses **2022** only as an order-rate robustness check.

The report has two parts. **Part I** implements the original proposal. It finds
that sharing an Amazon account is the strongest and most consistent correlate
of underestimating order frequency (odds ratios 2.34-4.35), while the
"unmonitored/impulsive buying" hypothesis receives only partial support. The
classification models have modest out-of-sample discrimination (test AUC
0.67-0.68), and there is no evidence that underestimators overspend per order.

**Part II** explains why the original binary question was too narrow and asks
better ones. Comparing the reported frequency category with the actual
order-rate category shows that miscalibration is common in both directions:
**70.6% of customers are accurate, 21.0% over-report and 8.4% under-report**.
Over-reporting, not underestimation, is the dominant error. Account sharing
predicts misreporting in both directions, and a model for "any misreporting"
reaches a test AUC of 0.64, similar to the rare-binary models. The large raw
spending gap between under-reporters and accurate reporters is almost entirely
explained by order volume; within a tight order-count window there is no
significant difference in spend as a share of income. The apparent "routine buying" pattern of under-reporters is also
mostly a volume artefact.

The main conclusion is methodological: the original proposal asked whether a
rare binary event (8.8% of defined customers) was associated with impulsive
buying, but the data are better described as a general calibration problem in
self-reported frequency. Sharing an account and the number of orders are the
key variables; the binary `underestimator` label hides most of the phenomenon.

# Part I — The original proposal
Statistical learning project on the Amazon purchase survey and transaction data.
Analysis year: **2021** (post-COVID online-buying paradigm), with **2022** as an
order-rate robustness check. All variables, models and results below are
produced by the numbered R scripts in the repository root; CSVs are local
outputs (gitignored) and figures live in `report/figures/`.

## 1. Data and analysis base

The survey has one row per customer (5,027 respondents); the purchase table has
one row per item (1,850,717 rows in the full history). Following the proposal:

- Each customer is restricted to one calendar year. **2021** keeps 467,870 item
  rows for 4,862 customers (96.7% of the survey) between 2021-01-01 and
  2021-12-31; **2022** keeps 442,230 rows for 4,868 customers.
- An **order** is one distinct `Order Date` for a customer (item rows are
  grouped by `Survey ResponseID` + `Order Date`). 2021 has 202,424 orders.
- `orders_per_month` = distinct orders / 12.
- `Q-amazon-use-how-oft` has three categories. Using the **upper bound of the
  reported range** ("Less than 5" -> 5, "5 - 10" -> 10) and excluding the open
  "More than 10 times per month" group (it cannot underestimate,
  `underestimator = NA`):
  **`underestimator = 1` when `orders_per_month` > reported upper bound**.
  In 2021, 4,490 customers have a defined underestimator and **393 are
  underestimators (8.8%)**; 372 customers answer "More than 10" and are
  excluded.
- Analysis subsets (proposal): full sample; **solo account**
  (`Q-amazon-use-howmany` == "1 (just me!)", 3,409 customers); **solo account +
  solo household** (`Q-amazon-use-hh-size` == "1 (just me!)", 1,045 customers).
- `Q-life-changes` is a comma-separated multi-select. It is split into
  **negative shocks** (lost a job, divorce; 616 customers) and **logistical
  changes** (moved, had a child, became pregnant; 1,220 customers). Substance
  use is coded as current use ("Yes": cigarettes 722, marijuana 1,020, alcohol
  2,152).

## 2. Per-order features and factor analysis (stage 02)

Total annual spend and total category counts would grow mechanically with order
volume, so all features are per-order or per-item intensities:

| Feature | Definition |
|---|---|
| `avg_spend_per_order` | mean of order spend (`price * quantity` summed per order) |
| `items_per_order` | mean number of item rows per order |
| `categories_per_order` | mean number of distinct categories per order |
| `avg_item_price` | mean item price across item rows |
| `sd_item_price` | standard deviation of item price |
| `pct_cheap_items` | share of item rows priced under \$15 |

There are 4,777 customers with complete features out of 4,862 (85 customers
have a single item, so their price standard deviation is missing; they are
dropped from the factor-analysis and clustering steps, as in the course labs'
`drop_na()` style. The spend-per-order regressions in stage 05 do not need the
price SD, so they keep these customers: 4,490 defined customers, of whom 83
are single-item.)

The correlation matrix shows `items_per_order` and `categories_per_order` move
almost together (r = 0.95), while `avg_spend_per_order` correlates with
`avg_item_price` (0.73) and `sd_item_price` (0.63) and negatively with
`pct_cheap_items` (-0.33).

**Factor analysis** (maximum likelihood on standardised features, varimax
rotation, regression scores, as in the course wine lab). A 2-factor solution
explains **77.5%** of the variance (41.6% + 35.8%); a 3-factor solution adds a
further weak factor (total 89.7%) that mostly splits `pct_cheap_items`, so the
2-factor solution is kept:

| Feature | Factor1 | Factor2 |
|---|---|---|
| `avg_spend_per_order` | 0.797 | 0.421 |
| `items_per_order` | -0.052 | 0.988 |
| `categories_per_order` | -0.058 | 0.957 |
| `avg_item_price` | 0.986 | -0.120 |
| `sd_item_price` | 0.803 | -0.037 |
| `pct_cheap_items` | -0.490 | 0.256 |
| Variance explained | 41.6% | 35.8% |

- **Factor1 = price level / high-ticket buying** (loads high on average item
  price, price dispersion and spend per order, negative on cheap-item share).
- **Factor2 = basket size / variety per order** (loads high on items and
  categories per order, moderately on spend per order).

## 3. K-means buying-style profiles (stage 03)

K-means on the standardised per-order features (K = 3; `nstart = 50`,
`set.seed(16487)`). The elbow plot bends around K = 3 and the mean silhouette
width is 0.488 (K = 2), **0.477 (K = 3)**, 0.299 (K = 4), 0.295 (K = 5), 0.268
(K = 6); K = 3 is close to the maximum and gives three interpretable profiles
(4,777 customers clustered):

| Feature | Cluster 1: high-variety cheap (n=522) | Cluster 2: high-ticket (n=258) | Cluster 3: small low-ticket (n=3,997) |
|:--------------------------|------:|------:|------:|
| Spend per order (\$) | 86.64 | 145.96 | 47.81 |
| Items per order | 4.72 | 1.99 | 1.95 |
| Categories per order | 3.67 | 1.68 | 1.67 |
| Average item price (\$) | 18.54 | 73.91 | 23.86 |
| SD item price (\$) | 25.61 | 141.60 | 28.70 |
| Cheap item share (<\$15) | 0.63 | 0.30 | 0.50 |

**Underestimator share by cluster** (bootstrap 95% percentile CIs, B = 2,000):

| Sample | Cluster 1 | Cluster 2 | Cluster 3 |
|---|---|---|---|
| Full sample | 9.5% [7.0, 12.2] (n=484) | **1.6% [0.4, 3.2]** (n=249) | 9.3% [8.4, 10.3] (n=3,674) |
| Solo account | 6.4% [3.9, 8.9] (n=361) | 1.5% [0.0, 3.5] (n=200) | 6.7% [5.7, 7.6] (n=2,612) |
| Solo account + household | 8.6% [3.9, 14.1] (n=128) | 1.3% [0.0, 4.0] (n=75) | 6.0% [4.3, 7.7] (n=784) |

The "low-price, high-variety" profile exists (cluster 1, ~11% of customers),
but underestimators are **not concentrated specifically there**: their share
in cluster 1 (9.5%) is almost identical to the mass low-ticket cluster 3
(9.3%), both full and solo. What stands out is a strong **depletion in the
premium cluster 2** (1.6% vs ~9.3% in the two cheap clusters), which holds in
every subset. The pattern therefore supports "underestimators buy cheaper
stuff" more than a distinct fragmented high-variety group.

![K-means elbow plot for K = 1 to 8.](figures/elbow_2021.png){width=78%}

![Silhouette plot for the chosen K = 3 solution.](figures/silhouette_2021.png){width=78%}

![Customers projected on the first two principal components, coloured by cluster.](figures/clusters_pca_2021.png){width=78%}

## 4. Classification of `underestimator` (stage 04)

Sample: 4,407 customers with defined `underestimator` and complete features
(393 underestimators, 8.9%); 83 single-item customers with a defined
underestimator are dropped (85 single-item in total; 2 report "More than 10").
Stratified 75/25 train/test split (`set.seed(16487)`): 3,304 train, 1,103 test
(99 test positives).

Models:

1. **Logistic baseline (hypothesis 1):** account sharing (`howmany`), household
   size (`hh_size`), age, income, education, gender.
2. **Logistic extended (hypothesis 2):** baseline + negative shock, logistical
   change, current smoking/marijuana/alcohol use, Factor1, Factor2 buying
   scores.
3. **Decision tree** (`rpart`, Gini, 1-SE pruning -> single root).
4. **Random forest** (`ntree = 300`, importance = TRUE).

Because only ~9% of customers are underestimators, a 0.5 probability threshold
predicts almost no positives. Discrimination is summarised by AUC and the
threshold trade-off table:

| Method                  | Accuracy | Sensitivity | Specificity | Precision |    F1 |   AUC |
|:------------------------|---------:|------------:|------------:|----------:|------:|------:|
| Logistic baseline (0.5) | 0.910 | 0.000 | 1.000 | NA | NA | 0.670 |
| Logistic extended (0.5) | 0.910 | 0.000 | 1.000 | NA | NA | **0.684** |
| Decision tree (0.5) | 0.910 | 0.000 | 1.000 | NA | NA | 0.500 |
| Random forest (0.5) | 0.909 | 0.010 | 0.998 | 0.333 | 0.020 | 0.683 |

NA = metric undefined (e.g. precision when no positive is predicted).

Logistic extended at lower thresholds (test set):

| Threshold | Accuracy | Sensitivity | Specificity | Precision | F1 |
|---:|---:|---:|---:|---:|---:|
| 0.1 | 0.706 | 0.606 | 0.716 | 0.174 | 0.270 |
| 0.2 | 0.877 | 0.141 | 0.949 | 0.215 | 0.171 |
| 0.3 | 0.908 | 0.030 | 0.994 | 0.333 | 0.056 |
| 0.5 | 0.910 | 0.000 | 1.000 | NA | NA |

**Extended logistic odds ratios** (95% CI, selected terms):

| Predictor | OR [95% CI] |
|---|---|
| Account shared by 2 vs 1 | 2.34 [1.75, 3.11] |
| Account shared by 3 vs 1 | 3.03 [1.81, 4.89] |
| Account shared by 4+ vs 1 | 4.35 [2.18, 8.22] |
| Household size 2 / 3 / 4+ vs 1 | 0.87 [0.61, 1.27] / 0.78 [0.51, 1.19] / 1.02 [0.69, 1.52] |
| Age 65+ vs 18-24 | 5.36 [2.51, 11.41] |
| Negative shock | 1.06 [0.72, 1.54] |
| Logistical change | 0.90 [0.66, 1.23] |
| Current smoker | 0.88 [0.60, 1.25] |
| Current marijuana use | 1.12 [0.81, 1.54] |
| Current alcohol use | 0.73 [0.56, 0.95] |
| Factor1 (price level) | **0.67 [0.53, 0.83]** |
| Factor2 (basket size / variety) | 1.03 [0.91, 1.15] |

(Full table in local `logit_extended_or_2021.csv`.)

- **Account sharing is the strongest predictor** (odds rise from 2.34x to 4.35x
  with 2 to 4+ account users); household size adds nothing once account sharing
  is included. Age also matters (older customers underestimate more).
- Adding shocks, substance use and buying scores improves test AUC only
  slightly (0.670 -> 0.684; random forest 0.683), so the extended model is
  **not a strong classifier** out of sample. The 1-SE rule prunes the decision
  tree to a single root (no splits), so it has no out-of-sample discrimination
  (AUC = 0.500).
- Among the hypothesis-2 variables, only **Factor1** is clearly associated:
  higher price-level buying lowers the odds of underestimating (OR 0.67),
  matching the cluster result that underestimators buy cheaper items.
  Negative shocks, substance use and variety (Factor2) show no clear
  association. Solo-account extended robustness (n test 782, 46 positives) has
  AUC 0.587, i.e. essentially no discriminative power in that subset.
- Random forest importance ranks Factor1 and Factor2 highest by Gini
  importance, while account sharing (`howmany`) has the highest mean decrease
  in accuracy.

![ROC curves on the test set.](figures/roc_2021.png){width=78%}

![Pruned decision tree (single root, no splits).](figures/tree_2021.png){width=95%}

![Random forest variable importance.](figures/rf_importance_2021.png){width=78%}

## 5. Spend per order and overspending (stage 05)

Raw annual spend would leak order count, so the outcomes are:

- `avg_spend_per_order`;
- **`overspending`** = residual of `avg_spend_per_order` after regressing it on
  income, household size, account sharing and self-reported frequency
  (`Q-amazon-use-how-oft`), i.e. the difference from what is expected for
  clients in the same situation. This expected-spend model fits weakly
  (adjusted R² = 0.005), so "overspending" mostly captures unexplained
  variation in spend per order.

Sample: 4,490 customers with defined underestimator (393 underestimators).
2021 life changes are crossed with `underestimator` via explicit interaction
columns (`underest_neg`, `underest_logist`).

**Group means, full sample:**

| Underestimator | Negative shock | n | Spend/order (\$) | Overspending (\$) |
|:--------------|:---------------|------:|-----------------:|-----------------:|
| 0 | 0 | 3,579 | 57.63 | -0.05 |
| 1 | 0 | 346 | 52.53 | -6.10 |
| 0 | 1 | 518 | 60.85 | 4.37 |
| 1 | 1 | 47 | 57.95 | 0.83 |

| Underestimator | Logistical change | n | Spend/order (\$) | Overspending (\$) |
|:--------------|:---------------|------:|-----------------:|-----------------:|
| 0 | 0 | 3,061 | 57.13 | -0.42 |
| 1 | 0 | 309 | 52.95 | -5.52 |
| 0 | 1 | 1,036 | 60.73 | 3.24 |
| 1 | 1 | 84 | 54.00 | -4.39 |

**Full-sample OLS focal coefficients** (estimate [95% CI], p):

| Term | Spend per order | Overspending |
|---|---|---|
| `underestimator` | -5.49 [-10.78, -0.21], p = 0.042 | -5.39 [-10.61, -0.17], p = 0.043 |
| `negative_shock` | 4.00 [-0.06, 8.05], p = 0.053 | 3.87 [-0.13, 7.87], p = 0.058 |
| `logistical_shock` | 3.29 [0.21, 6.37], p = 0.036 | 3.28 [0.22, 6.33], p = 0.036 |
| `underest_neg` | 3.00 [-10.82, 16.83], p = 0.670 | 2.99 [-10.80, 16.78], p = 0.671 |
| `underest_logist` | -2.82 [-13.77, 8.13], p = 0.614 | -2.76 [-13.65, 8.12], p = 0.619 |
| Adjusted R² | 0.008 | 0.003 |

**Solo subsets** (same focal terms, focal cells get small):

- Solo account (n = 3,246; 200 underestimators; 24 underestimators with a
  negative shock): `underestimator` -8.23 [-15.79, -0.67], p = 0.033;
  `underest_neg` +3.31 [-17.10, 23.73], p = 0.750; `underest_logist` -0.78
  [-18.13, 16.56], p = 0.929. Overspending: `underestimator` -7.98
  [-15.53, -0.44], p = 0.038.
- Solo account + solo household (n = 1,007; 59 underestimators; only **6**
  underestimators with a negative shock): `underestimator` -5.71
  [-20.10, 8.68], p = 0.437; `underest_neg` -9.51 [-54.42, 35.41], p = 0.678;
  `logistical_shock` +8.07 [0.86, 15.28], p = 0.028.

Conclusions: the hypothesis that negative life shocks push unmonitored buyers
to overspend is **not supported**. Interaction estimates are close to zero and
very imprecise (p > 0.6), and the smallest solo cell has only 6 observations
(indicative only, not interpreted).
In the full sample and the solo-account subset, being an underestimator is
associated with spending **significantly less per order** (~\$5.5-8.2 less,
p < 0.05), not more; in the smallest solo-account + solo-household subset the
point estimate is similar (-\$5.71) but not significant (p = 0.44). This is
consistent with the cluster/classification finding of cheaper baskets among
underestimators. Logistical changes (moving, child, pregnancy) are associated
with a modest increase in spend per order (~\$3.3 in the full sample), while
negative shocks are only marginally significant (~\$4.0, p = 0.05-0.06).

![Regression diagnostics for the spend-per-order model.](figures/regression_diagnostics_2021.png){width=95%}

## 6. 2022 robustness check (stage 06)

The survey has no timestamp, so we cannot check whether respondents answered
before or after their 2021 purchases (limitation). We can check whether order
rates and the derived underestimator are stable in 2022:

| Year | Customers | Orders | Mean orders/month | Median orders/month | Underestimators / defined | Solo account underest. % | Solo acct+hh underest. % |
|---|---:|---:|---:|---:|---:|---:|---:|
| 2021 | 4,862 | 202,424 | 3.47 | 2.42 | 393 / 4,490 (8.8%) | 6.2% | 5.9% |
| 2022 | 4,868 | 194,308 | 3.33 | 2.25 | 294 / 4,491 (6.5%) | 4.4% | 4.7% |

The last two columns give underestimator prevalence among solo-account
customers and among solo-account + solo-household customers with a defined
underestimator. Order rates are slightly lower in 2022 and the underestimator
prevalence falls from 8.8% to 6.5%. Among the 4,760 customers present in both
years, the status is fairly persistent but not identical (defined in both
years):

| 2021 / 2022 | 0 | 1 |
|---|---:|---:|
| 0 | 3,918 | 79 |
| 1 | 178 | 215 |

So order rates and underestimator prevalence are modestly lower in 2022 but the
same customers' status is fairly persistent. Only order rates and prevalence
are checked for 2022: full models were not re-run on 2022 (agreed scope), so
the 2021 association directions are not re-tested, and habits/survey timing
remain uncertain (D007).

## 7. Overall conclusions

1. **Hypothesis 1 (shared accounts/households) receives the clearest support.**
   Account sharing is the strongest and most consistent correlate of
   underestimating (OR 2.34-4.35 depending on number of account users), while
   household size and the life-shock/substance-use block do not predict it
   once sharing is controlled for.
2. **Hypothesis 2 (unmonitored/impulsive buying) is only partially supported.**
   A "low-price, high-variety" buying style exists, but underestimators are
   not concentrated in that cluster; instead they are strongly depleted in the
   high-ticket cluster and spend less per order. Factor1 (price level /
   high-ticket buying; higher = higher prices) is the only buying-style score
   associated with underestimating (OR 0.67, i.e. higher price-level buying
   lowers the odds; underestimators buy cheaper items), and adding factor
   scores improves test AUC only marginally
   (0.670 -> 0.684). Predicted probabilities are hard to calibrate because
   underestimators are rare (~9%).
3. **No evidence linking underestimation to overspending.** Underestimators
   spend less per order, and underestimator x negative-shock interactions for
   spend per order and overspending are null and imprecise in the full and solo
   samples.
4. **Robustness.** 2022 order rates are slightly lower (3.33 vs 3.47
   orders/month) and underestimator prevalence lower (6.5% vs 8.8%), but the
   same customers' status is moderately persistent.

## 8. Limitations

- Survey has no timestamp (D007); 2021 life changes are assumed to be 2021
  events; the survey answers are treated as contemporary with 2021.
- `Q-amazon-use-how-oft` has only three coarse categories; the upper-bound
  threshold (with the open "More than 10" group excluded) is a modelling
  choice (D011). A stricter/looser cutoff would change prevalence.
- Orders are identified by date only; multiple same-day orders are merged.
- 85 single-item customers lack price SD and are excluded from factor-based
  steps (83 of them also drop out of the classification sample because their
  `underestimator` is undefined); 16,609 item rows have an empty category
  (treated as missing for
  distinct-category counts).
- Expected-spend model has very low explanatory power (adj R² = 0.005), so
  "overspending" is noisy; results are observational, not causal.
- Underestimator classes are imbalanced; no resampling/class-weighting was
  used because it is outside the supplied course labs. The solo-household
  negative-shock cell has only 6 customers, so those estimates are indicative
  only.
- R code follows the course scope (base R + dplyr/ggplot2 constructs from the
  labs; no `data.table` anywhere). Necessary I/O/lookup/date helpers outside
  the lab code (`write.csv`, `match`, `as.Date`/`format`, `grepl`, `png`) and
  the few extra summary helpers are flagged in the scripts and in
  `docs/decisions.md` (D012, D016).

## 9. From underestimation to miscalibration: why the question changes

Part I answers the proposal's questions, but it also exposes their measurement
limits. Three points motivate the reframing in Part II.

First, `underestimator` is a **rare tail**. With the strict upper-bound cutoff
and the open "More than 10 times per month" group excluded, only 393 of 4,490
defined customers (8.8%) are underestimators. The cutoff is a modelling choice,
not a natural boundary: an alternative comparison of the actual rate with the
midpoint of each reported range gives a higher prevalence of about 26%. With
a rare positive class, accuracy is dominated by the negative class and a 0.5
probability threshold predicts almost no positives.

Second, the survey asks about **Amazon use**, not specifically about **orders**.
A respondent may count browsing, searching or checking a delivery as "using
Amazon". This makes over-reporting at least as plausible as under-reporting and
means the binary label mixes memory error with a definitional difference.

Third, the proposal's **shock interaction is underpowered**. The cells
`underestimator = 1` and `negative_shock = 1` contain 47 customers in the full
sample, 24 in the solo-account subset and only 6 in the solo-account +
solo-household subset. A null interaction in those cells is not evidence that
shocks do not matter. The "overspending" residual is also noisy: the expected
spend model explains only about 0.5% of the variance in spend per order.

Part II therefore treats the original analysis as **confirmatory** and asks a
different, **exploratory** set of questions: what is the direction and size of
the reporting error, who makes it, whether it translates into financial
exposure once order volume is controlled, and whether underestimators really
buy in a more routine or fragmented way. These questions were not pre-specified
in the proposal; they are reported as exploratory evidence, not as a second
confirmatory test.

# Part II — Exploratory reframing

Part II uses the same 2021 customer and transaction data, plus the 2022
order-rate file, to ask questions that the original binary analysis was not
designed to answer. It is produced by `07_explore.R` and is explicitly
exploratory: the questions below were chosen after seeing the Part I results.

## 10. Direction of misreporting: over-reporting is the common error

Instead of the rare binary `underestimator` (8.8% of defined, or 8.1% of all,
2021 customers), we
compare the self-reported category with the category implied by actual order
rate (`<5`, `5-10`, `>10` orders/month, same cutoffs as D011):

| Reported frequency | Actual <5 | Actual 5-10 | Actual >10 |
|---|---:|---:|---:|
| Less than 5 times per month (n=3,107) | 91.1% | 8.0% | 0.9% |
| 5 - 10 times per month (n=1,383) | 56.5% | 34.2% | 9.3% |
| More than 10 times per month (n=372) | 25.0% | 40.1% | 34.9% |

Across all 4,862 customers in the 2021 order data:

- **70.6% accurate**
- **21.0% over-report** (report a higher category than their actual rate)
- **8.4% under-report**

The binary `underestimator` used in stages 02-05 discarded the larger
over-reporting group. `direction` compares the reported category with the
actual-rate bin (`<5`, `5-10` for 5-10 orders/month, `>10`; exact-10 cases fall
in `5-10`). Accuracy falls steeply with actual volume: 76.4% of
customers with <5 orders/month are accurate, 54.4% at 5-10, 45.2% at 10-20 and
40.0% at 20+. Spearman correlation between actual orders/month and the midpoint
of the reported category is 0.56.

![Self-reported frequency versus actual monthly order rate.](figures/explore_calibration_2021.png){width=80%}

## 11. Who misreports? Sharing makes both directions more likely

- Accuracy by number of Amazon-account users: **76.0%** (1 user), **58.8%**
  (2), **52.1%** (3), **48.9%** (4+). A logistic model for *any* misreporting
  (vs accurate) gives OR 2.09 [1.79, 2.43] for 2 users, 2.83 [2.16, 3.72] for 3
  and 3.20 [2.23, 4.59] for 4+ vs 1 user, controlling demographics, shocks,
  substance use and factor scores.
- A multinomial model for direction (accurate = reference) shows sharing raises
  **both** over-reporting (RRR 1.93, 2.39 and 2.88 for 2, 3 and 4+ users)
  and under-reporting (RRR 2.57, 4.31 and 4.27).
- Relative to the \$150,000+ reference group, respondents with income below
  \$100,000 have lower odds of misreporting in both directions: over-report
  RRR 0.51-0.71 (p < 0.05) and under-report RRR 0.57-0.70 (p < 0.05 except
  \$50,000-\$74,999, p = 0.094), so the highest-income group has the higher
  error odds. The \$100,000-\$149,999 contrast is not significant (over-report
  RRR 0.88, p = 0.38; under-report RRR 1.06, p = 0.79). In the multinomial
  model, older age raises under-reporting specifically (RRR 3.54 for 65+ vs
  18-24) and higher Factor1 reduces it (under-report RRR 0.70); in the
  any-misreport model, male gender lowers continuous discrepancy and higher
  Factor1 reduces misreporting (inaccurate OR 0.90 [0.83, 0.98]).
- Continuous `log((orders_per_month + 0.1) / reported_midpoint)` model:
  R² = 0.093 (n = 4,777); the strongest terms are sharing (+0.31 to +0.48),
  age (+0.19 to +0.48), male (−0.13), smoker (−0.12), Factor1 (−0.09) and
  alcohol (−0.07).
- An "any misreport / accurate" model on a stratified 75/25 test split
  (n = 1,195; prevalence 29.9%) has test AUC 0.638, similar to or slightly
  below the 0.67-0.68 for the rare binary `underestimator`, with older age and
  account sharing remaining the main drivers.

![Self-report accuracy by number of Amazon-account users.](figures/explore_accuracy_sharing_2021.png){width=80%}

## 12. Financial exposure: raw gap is volume, not residual splurging

Raw medians by direction (accurate / over-report / under-report):

| Metric | Accurate | Over-report | Under-report |
|---|---:|---:|---:|
| Actual orders/month | 1.67 | 3.33 | 7.96 |
| Total spend 2021 (\$) | 1,014 | 1,956 | 4,660 |
| Spend as % of income midpoint | 1.89% | 2.75% | 6.94% |

But this is almost entirely order volume. Within a tight volume window
(70-120 orders/year; n = 627: 335 accurate, 130 over, 162 under):

- Median total spend is \$4,241 / \$4,541 / \$4,053 (no under-report premium).
- Median spend-income% is 5.02% / 5.00% / 6.60%.
- A regression of `log(spend_income_pct + 1)` on `log(n_orders)`, income, age,
  gender and direction gives direction terms of +0.007 (p = 0.81) for
  over-report and +0.020 (p = 0.48) for under-report. So there is **no robust
  evidence that self-report error adds spending beyond the extra orders**;
  the strong raw gap reflects that heavy buyers both order more and report
  lower categories.

## 13. Routine vs fragmented buying: mostly confounded by volume

Raw means differ strongly and looked like "routine/subscription buying"
(repeat ASINs 14.8% vs 7.5% of rows, category concentration HHI 0.046 vs
0.165, gift-card use 45.8% vs 25.8%, consumables 14.2% vs 10.3%). But in the
tight volume window (70-120 orders/year) almost all of it disappears:

| Feature (means in window) | Accurate | Over-report | Under-report |
|---|---:|---:|---:|
| Repeat-row share | 0.131 | 0.134 | 0.157 |
| Repeat-ASIN spend share | 0.171 | 0.174 | 0.189 |
| Distinct categories per row | 0.513 | 0.510 | 0.505 |
| Category entropy per row | 0.744 | 0.739 | 0.727 |
| Category HHI | 0.043 | 0.047 | 0.054 |
| Bulk (qty > 1) row share | 0.051 | 0.053 | 0.051 |
| Any gift-card purchase | 0.439 | 0.477 | 0.407 |
| Consumable spend share | 0.140 | 0.139 | 0.135 |
| Order-gap CV | 0.957 | 0.955 | 0.977 |
| Other-state shipping rows | 0.062 | 0.081 | 0.062 |

Residual differences for under-reporters are small: slightly more repeat
items and slightly lower category diversity. Treating missing shipping states
(`""`) as missing, other-state shipping does not distinguish under-reporters
from accurate reporters (0.062 vs 0.062 in the window; OR 1.10 [0.87, 1.38]).
The apparent other-state association disappears once missing states are fixed.
Caveat: about 4.8% of 2021 item rows (22,647 rows, 2,191 customers) have a
blank shipping state. Most are gift cards and gift wraps (8,589 of 9,966 gift
rows), plus downloadable video games, e-books and some food, so dropping them
assumes these hidden-shipping orders are unrelated to reporting error.

## 14. Shocks and vulnerabilities as main effects, and 2022 change

- Main-effect models (n = 4,843 for orders and total spend; n = 4,771 for
  spend/income) explain almost nothing: `orders_per_month` R² = 0.003,
  `total_spend` R² = 0.003, `spend_income_pct` R² = 0.014. Negative life
  shocks have **no main effect** on orders/month (−0.03, p = 0.83) or spend
  (+\$160, p = 0.19), but are associated with a higher spend/income%
  (+1.64 points, p < 0.001). Logistical changes are null.
- `spend_income_pct` is higher for wheelchair users (+3.06, p < 0.001),
  diabetes (+0.68, p = 0.056), marijuana use (+0.75, p = 0.009), and lower for
  alcohol (−0.85, p < 0.001); current smoking is not significant (−0.15,
  p = 0.64). These are observational, small-R² associations and not causal.
- 2021 → 2022 median change in orders/month (`07_explore.R`): −0.08 for no
  shock, −0.08 for negative shock (relative −3.7% vs −6.9%), and −0.17 for
  negative + logistical shock; median 2021→2022 spend change is −\$124 for
  negative shock vs −\$28 without. Customers who under-reported in 2021 had a
  median change of −1.75 orders/month (mean reversion), vs −0.08 for others.
  The 102 customers with 2021 orders but no 2022 purchases enter as 0 orders and
  \$0 spend (no 2022 row), not as missing data.
- **165 survey respondents have no 2021 orders** (132 report <5/month, 24
  report 5-10, 9 report >10). Of these, 108 have 2022 purchases, with median
  0.33 orders/month. Including them as zero-order customers would strengthen the
  over-reporting tail; they are currently absent from the 2021 customer file.

## 15. Bottom line

The weak original classification is mostly a problem of **measure and
question framing**, not a total absence of signal. Under-reporting is a rare
tail; the larger phenomenon is general miscalibration, especially
over-reporting at low volume and under-reporting among very heavy buyers.
Account sharing predicts any misreporting strongly (OR 2.09-3.20) and in both
directions. Financial differences are largely explained by order volume, not
by overspending per order. The "routine buying" pattern is mostly a volume
artefact once compared within the same order count. The most promising next
questions are therefore (1) direction/magnitude of miscalibration, (2) account
sharing and reporting for other users, and (3) targeted tests of vulnerable
groups.

## 16. General conclusions and recommendations

1. **The original hypotheses are not equally supported.** Account sharing is a
   robust correlate of underestimating (OR 2.34-4.35), while the
   unmonitored/impulsive-buying hypothesis is only partially supported. The
   binary classification is weak out of sample (AUC 0.67-0.68), and there is no
   evidence that underestimators spend more per order.
2. **The more useful outcome is calibration, not a rare binary label.** The
   dominant error is over-reporting at low order volumes, while under-reporting
   is concentrated among very heavy buyers. The binary `underestimator`
   captures only the smaller tail.
3. **Account sharing matters in both directions.** It predicts any misreporting
   (OR 2.09-3.20) and raises both over- and under-reporting. This is consistent
   with the idea that respondents do not fully observe orders placed by other
   people on the same account, but the data are observational and cannot prove
   the mechanism.
4. **Financial exposure is mostly order volume.** The raw gap in annual spend
   and spend/income between under-reporters and accurate reporters is large, but
   it disappears once the number of orders is held constant. The project finds
   no robust evidence of additional "overspending" beyond buying more often.
5. **Routine vs impulse buying is not identified by these features.** Raw
   differences in repeat purchases and gift cards are largely explained by
   volume, and no other-state shipping association survives once missing
   shipping states are treated as missing.
6. **Measurement recommendations.** Future survey work should (i) ask for a
   numeric order frequency or a continuous estimate rather than three coarse
   categories, (ii) separate "using Amazon" from "placing orders", (iii)
   timestamp the survey relative to the transaction window, and (iv) include
   respondents with zero orders instead of dropping them. Shock analyses need
   larger samples or a different design.

### Limitations

The analysis is observational and cannot establish causal effects. The survey
has no response timestamp, so 2021 answers are assumed to describe 2021
behaviour. Orders are identified by date only, so multiple orders on the same
day are merged. Customers with a single item (85 in 2021) lack a price standard
deviation and are excluded from the factor-analysis and clustering steps (but
not from the spend-per-order regressions). The exploratory analysis
uses listwise-complete factor scores (n = 4,777) and a volume window of 70-120
orders/year to compare buying styles; that window is a design choice. Results
for small cells, especially the solo-household shock cells, are indicative only
and are not interpreted.
Finally, the 2022 check only recomputes order rates and underestimator
prevalence; the full models are not re-estimated on 2022.

For privacy, cells with fewer than about 10 respondents are not interpreted:
the survey microdata are not published, so these counts are treated as
non-identifying and no small cell is used to draw conclusions.

# Appendix A — Code excerpts

The full pipeline is in the numbered R scripts. The excerpts below show the
definitions that drive the main results.

## A.1 Defining orders and `underestimator` (`01_build_dataset.R`)

```r
upper_map <- c("Less than 5 times per month" = 5,
               "5 - 10 times per month"      = 10,
               "More than 10 times per month" = NA_real_)
customers$reported_upper <- as.numeric(upper_map[reported_often])
customers$underestimator <- ifelse(is.na(customers$reported_upper), NA_integer_,
                                   as.integer(customers$orders_per_month >
                                              customers$reported_upper))
```

## A.2 Stratified split and models (`04_classification.R`)

```r
set.seed(16487)
train_index <- unlist(
  lapply(split(seq_len(nrow(dat)), dat$Y), function(ind) {
    sample(ind, size = floor(0.75 * length(ind)))
  })
)
train_dat <- dat[train_index, ]
test_dat <- dat[-train_index, ]

baseline_formula <- Y ~ howmany + hh_size + age + income + education + gender
extended_formula <- Y ~ howmany + hh_size + age + income + education + gender +
  negative_shock + logistical_shock + current_smoker + current_marijuana +
  current_alcohol + factor1 + factor2

logit_base <- glm(baseline_formula, data = train_dat, family = binomial)
logit_ext  <- glm(extended_formula, data = train_dat, family = binomial)
```

## A.3 Expected spend and overspending (`05_regression.R`)

```r
dat <- transform(dat,
                 underest_neg = underestimator * negative_shock,
                 underest_logist = underestimator * logistical_shock)

expected_fit <- lm(avg_spend_per_order ~ income + hh_size + howmany + how_oft,
                   data = dat)
dat$expected_spend <- fitted(expected_fit)
dat$overspending <- residuals(expected_fit)
```

## A.4 Direction of misreporting (`07_explore.R`)

```r
b <- ifelse(metrics$orders_per_month < 5, "<5",
            ifelse(metrics$orders_per_month <= 10, "5-10", ">10"))
b <- factor(b, levels = c("<5", "5-10", ">10"))
rep_cat <- ifelse(metrics$reported_often == "Less than 5 times per month", "<5",
                  ifelse(metrics$reported_often == "5 - 10 times per month", "5-10", ">10"))
lev <- c("<5", "5-10", ">10")
diff_cat <- as.integer(factor(rep_cat, levels = lev)) - as.integer(b)
metrics$direction <- factor(ifelse(diff_cat == 0, "accurate",
                                   ifelse(diff_cat > 0, "over_report", "under_report")),
                            levels = c("accurate", "over_report", "under_report"))
```

```{=latex}
\newpage
```

# Appendix B — Reproducibility

The scripts are numbered in execution order and split into two parts. Stages
`01`-`06` are **Part I** (the original proposal, confirmatory) and are
orchestrated by `run_all.R`; stage `07` is **Part II** (exploratory) and is run
separately. `docs/script-map.md` documents each script, its inputs and outputs
and how the stages fit together.

The scripts expect the local `survey.csv` and `amazon-purchases.csv` files in the
repository root. Generated CSVs are gitignored and are not committed.

```r
Rscript run_all.R               # Part I: `01`-`05` for 2021, `01` for 2022, then `06`
Rscript 07_explore.R            # Part II: needs 01 for 2021-2022, 02-03 for 2021, survey.csv, item CSVs
```

Seeds: `set.seed(16487)` for clustering and train/test splits, `set.seed(124)`
for bootstrap confidence intervals, and `set.seed(123)` for the random forest
and the exploratory multinomial model.

Main local outputs: `customers_2021.csv`, `orders_2021.csv`,
`features_2021.csv`, `clusters_2021.csv`, `classification_results_2021.csv`,
`classification_thresholds_2021.csv`, `regression_coefs_2021.csv`,
`regression_group_means_2021.csv`, `robustness_2022.csv` and
`explore_metrics_2021.csv`. Figures are in `report/figures/`.

The PDF is built from Markdown with pandoc and XeLaTeX. From the repository
root, run:

```sh
./report/build_pdf.sh
./report/build_pdf_5p.sh
```

The scripts write `report/report.pdf` and `report/report_5p.pdf`. They require a
`pandoc` binary and a working XeLaTeX installation; the build helpers live in
`report/build_pdf.sh` and `report/build_pdf_5p.sh`, and the LaTeX header in
`report/report_header.tex`.
