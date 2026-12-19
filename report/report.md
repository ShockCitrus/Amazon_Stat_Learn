# Why do actual and self-reported Amazon order frequencies differ?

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
| `pct_cheap_items` | share of item rows priced under $15 |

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
stuff" more than a distinct fragmented high-variety group. Figures:
`report/figures/elbow_2021.png`, `silhouette_2021.png`,
`clusters_pca_2021.png`.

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

| Method | Accuracy | Sensitivity | Specificity | Precision | F1 | AUC |
|---|---:|---:|---:|---:|---:|---:|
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
  in accuracy (see `report/figures/rf_importance_2021.png`).
- Figures: `report/figures/roc_2021.png`, `tree_2021.png`,
  `rf_importance_2021.png`.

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

| Underestimator | Negative shock | n | Spend/order ($) | Overspending ($) |
|---|---|---:|---:|---:|
| 0 | 0 | 3,579 | 57.63 | -0.05 |
| 1 | 0 | 346 | 52.53 | -6.10 |
| 0 | 1 | 518 | 60.85 | 4.37 |
| 1 | 1 | 47 | 57.95 | 0.83 |

| Underestimator | Logistical change | n | Spend/order ($) | Overspending ($) |
|---|---|---:|---:|---:|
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
very imprecise (p > 0.6), and the smallest solo cell has only 6 observations.
In the full sample and the solo-account subset, being an underestimator is
associated with spending **significantly less per order** (~$5.5-8.2 less,
p < 0.05), not more; in the smallest solo-account + solo-household subset the
point estimate is similar (-$5.71) but not significant (p = 0.44). This is
consistent with the cluster/classification finding of cheaper baskets among
underestimators. Logistical changes (moving, child, pregnancy) are associated
with a modest increase in spend per order (~$3.3 in the full sample), while
negative shocks are only marginally significant (~$4.0, p = 0.05-0.06).
Diagnostics figure: `report/figures/regression_diagnostics_2021.png`.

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

| 2021 \ 2022 | 0 | 1 |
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
   scores improves test AUC only marginally (0.670 -> 0.684). Predicted
   probabilities are hard to calibrate because underestimators are rare (~9%).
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
- 85 single-item customers lack price SD and are excluded from the factor
  analysis and clustering (they stay in the stage 05 regressions; 83 of them
  also drop out of the classification sample because their `underestimator` is
  undefined); 16,609 item rows have an empty category (treated as missing for
  distinct-category counts).
- Expected-spend model has very low explanatory power (adj R² = 0.005), so
  "overspending" is noisy; results are observational, not causal.
- Underestimator classes are imbalanced; no resampling/class-weighting was
  used because it is outside the supplied course labs. The solo-household
  negative-shock cell has only 6 customers, so those estimates are indicative
  only and are not interpreted.
- Cells with fewer than about 10 respondents are treated as indicative and not
  interpreted for privacy: the survey microdata are not published, so these
  counts are treated as non-identifying.
- R code follows the course scope (base R + dplyr/ggplot2 constructs from the
  labs; no `data.table` anywhere). Necessary I/O/lookup/date helpers outside
  the lab code (`write.csv`, `match`, `as.Date`/`format`, `grepl`, `png`) and
  the few extra summary helpers are flagged in the scripts and in
  `docs/decisions.md` (D012, D016).

## 9. Reproducing

```r
# from the repository root; requires local survey.csv and amazon-purchases.csv
Rscript run_all.R
# or individually:
Rscript 01_build_dataset.R 2021   # -> amazon_2021.csv, customers_2021.csv
Rscript 02_features.R 2021        # -> orders_2021.csv, features_2021.csv (+ FA outputs)
Rscript 03_clustering.R 2021      # -> clusters_2021.csv, cluster profiles/shares
Rscript 04_classification.R 2021  # -> classification results/ORs
Rscript 05_regression.R 2021      # -> regression coefficients/group means
Rscript 01_build_dataset.R 2022   # -> amazon_2022.csv, customers_2022.csv
Rscript 06_robustness.R           # -> robustness_2022.csv
```

Seeds: `set.seed(16487)` for clustering/train-test splits, `set.seed(124)` for
bootstrap CIs, `set.seed(123)` for random forest. Figures are written to
`report/figures/`. CSV outputs are local and gitignored (D002).
