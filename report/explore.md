# Exploratory follow-up: calibration, reporting bias and routine buying

This is an exploratory add-on to [`report.md`](report.md), produced by
`07_explore.R`. It does not replace stages 02-05; it asks different questions
about the same 2021 data (and the 2022 order-rate file) to see whether the weak
binary-classification results hid a clearer signal. Local output:
`explore_metrics_2021.csv` (gitignored).

## 1. Direction of misreporting: over-reporting is the common error

Instead of the rare binary `underestimator` (8.8% of defined customers), we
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
over-reporting group. Accuracy falls steeply with actual volume: 76.4% of
customers with <5 orders/month are accurate, 54.4% at 5-10, 45.2% at 10-20 and
40.0% at 20+. Spearman correlation between actual orders/month and the midpoint
of the reported category is 0.56. Figure:
`report/figures/explore_calibration_2021.png`.

## 2. Who misreports? Sharing makes both directions more likely

- Accuracy by number of Amazon-account users: **76.0%** (1 user), **58.8%**
  (2), **52.1%** (3), **48.9%** (4+). A logistic model for *any* misreporting
  (vs accurate) gives OR 2.09 [1.79, 2.43] for 2 users, 2.83 [2.16, 3.72] for 3
  and 3.20 [2.23, 4.59] for 4+ vs 1 user, controlling demographics, shocks,
  substance use and factor scores. Figure:
  `report/figures/explore_accuracy_sharing_2021.png`.
- A multinomial model for direction (accurate = reference) shows sharing raises
  **both** over-reporting (RRR 1.93, 2.39 and 2.88 for 2, 3 and 4+ users) and
  under-reporting (RRR 2.57, 4.31 and 4.27).
- Relative to the $150,000+ reference group, respondents with income below
  $100,000 have lower odds of misreporting in both directions: over-report
  RRR 0.51-0.71 (p < 0.05) and under-report RRR 0.57-0.70 (p < 0.05 except
  $50,000-$74,999, p = 0.094), so the highest-income group has the higher
  error odds. The $100,000-$149,999 contrast is not significant (over-report
  RRR 0.88, p = 0.38; under-report RRR 1.06, p = 0.79). In the multinomial
  model older age raises under-reporting specifically (RRR 3.54 for 65+ vs
  18-24) and higher Factor1 reduces it (under-report RRR 0.70); in the
  any-misreport model male gender lowers the continuous discrepancy and higher
  Factor1 reduces misreporting (inaccurate OR 0.90 [0.83, 0.98]).
- Continuous `log((orders_per_month + 0.1) / reported_midpoint)` model:
  R² = 0.093 (n = 4,777); the strongest terms are sharing (+0.31 to +0.48),
  age (+0.19 to +0.48), male (−0.13), smoker (−0.12), Factor1 (−0.09) and
  alcohol (−0.07).
- An "any misreport / accurate" model on a stratified 75/25 test split
  (n = 1,195; prevalence 29.9%) has test AUC 0.638, similar to or slightly
  below the 0.67-0.68 for the rare binary `underestimator`, with older age and
  account sharing remaining the main drivers.

## 3. Financial exposure: raw gap is volume, not residual splurging

Raw medians by direction (accurate / over-report / under-report):

| Metric | Accurate | Over-report | Under-report |
|---|---:|---:|---:|
| Actual orders/month | 1.67 | 3.33 | 7.96 |
| Total spend 2021 ($) | 1,014 | 1,956 | 4,660 |
| Spend as % of income midpoint | 1.89% | 2.75% | 6.94% |

But this is almost entirely order volume. Within a tight volume window
(70-120 orders/year; n = 627: 335 accurate, 130 over, 162 under):

- Median total spend is $4,241 / $4,541 / $4,053 (no under-report premium).
- Median spend-income% is 5.02% / 5.00% / 6.60%.
- A regression of `log(spend_income_pct + 1)` on `log(n_orders)`, income, age,
  gender and direction gives direction terms of +0.007 (p = 0.81) for
  over-report and +0.020 (p = 0.48) for under-report. So there is **no robust
  evidence that self-report error adds spending beyond the extra orders**;
  the strong raw gap reflects that heavy buyers both order more and report
  lower categories.

## 4. Routine vs fragmented buying: mostly confounded by volume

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

## 5. Shocks and vulnerabilities as main effects, and 2022 change

- Main-effect models (n = 4,843 for orders and total spend; n = 4,771 for
  spend/income) explain almost nothing: `orders_per_month` R² = 0.003,
  `total_spend` R² = 0.003, `spend_income_pct` R² = 0.014. Negative life
  shocks have **no main effect** on orders/month (−0.03, p = 0.83) or spend
  (+$160, p = 0.19), but are associated with a higher spend/income%
  (+1.64 points, p < 0.001). Logistical changes are null.
- `spend_income_pct` is higher for wheelchair users (+3.06, p < 0.001),
  diabetes (+0.68, p = 0.056), marijuana use (+0.75, p = 0.009), and lower for
  alcohol (−0.85, p < 0.001); current smoking is not significant (−0.15,
  p = 0.64). These are observational, small-R² associations and not causal.
- 2021 → 2022 median change in orders/month: −0.08 for no shock, −0.08 for
  negative shock (relative −3.7% vs −6.9%), and −0.17 for negative +
  logistical shock; median 2021→2022 spend change is −$124 for negative shock
  vs −$28 without. Customers who under-reported in 2021 had a median change of
  −1.75 orders/month (mean reversion), vs −0.08 for others. The 102 2021
  customers without 2022 purchases enter as 0 orders and $0 spend.
- **165 survey respondents have no 2021 orders** (132 report <5/month, 24
  report 5-10, 9 report >10). Of these, 108 have 2022 purchases, with median
  0.33 orders/month. Including them as zero-order customers would strengthen the
  over-reporting tail; they are currently absent from the 2021 customer file.

## 6. Bottom line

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

## Reproducing

```r
# requires local outputs of 01 for 2021 and 2022, 02-03 for 2021,
# and the raw files survey.csv, amazon_2021.csv and amazon_2022.csv
Rscript 07_explore.R
```

Outputs: local `explore_metrics_2021.csv` and figures
`report/figures/explore_calibration_2021.png`,
`report/figures/explore_accuracy_sharing_2021.png`.
