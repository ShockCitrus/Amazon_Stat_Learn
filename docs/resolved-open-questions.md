# Resolved data and analysis questions

Brief record of the substantive open questions resolved during the
`feature/metaluni-scripts` review (2026-12-22), what we chose, and why.
Administrative branch/merge decisions are in `docs/decisions.md` (D013).

## Missing values and survey blanks

- **Blank `Q-life-changes`:** treated as “none of the listed changes”, while
  true `NA` stays `NA`.
  - *Why:* the field is multi-select with comma-separated labels and no “none”
    option; 3,384 of 5,027 survey rows are blank. A blank cell is the normal
    export representation of no selected options. This is an explicit
    assumption: if a blank later turns out to mean “skipped”, shock flags should
    be recoded to `NA`.
- **`"Prefer not to say"` for substance use:** coded `NA`, not `0`.
  - *Why:* refusing to answer is not evidence of “No” or “stopped in the recent
    past”; coding it `0` would bias the substance-use predictors.
- **Blank or `NA` solo-account / solo-household flags:** coded `NA`, not `0`.
  - *Why:* only the explicit `"1 (just me!)"` answer means solo; missing answers
    should not silently become “not solo”.
- **Blank/missing `Category`:** treated as unknown variety (`NA`), not zero.
  - *Why:* an item with no category record does not mean the order contained
    zero categories. Orders whose item rows all have blank `Category` get
    `n_categories = NA`; customer `categories_per_order` is `NA` when all of
    that customer's orders have unknown categories. Mixed orders still count
    distinct nonblank categories.
- **Single-item customers:** `sd_item_price` remains `NA`, and these customers
  are excluded from complete-case factor analysis and downstream models, with
  the excluded counts printed.
  - *Why:* the standard deviation of one observation is undefined; setting it
    to `0` would invent certainty. All 85 single-item 2021 customers are
    excluded from FA; 2 additional customers are excluded because all their
    category values are missing (4,775 of 4,862 remain for FA).
- **Complete-case exclusion:** rows with missing outcomes/controls are dropped
  and the drop counts are printed rather than silently imputed.
  - *Why:* keeps the student-level models transparent. Because
    `"Prefer not to say"` and unknown categories are now `NA`, the 2021
    classification sample is 4,349 customers (387 Yes) rather than the earlier
    4,407 (393 Yes); this is the expected consequence of not treating missing
    answers as valid zeros.
- **Duplicate or unmatched IDs:** duplicate survey IDs keep the first row with a
  warning; purchase rows with no matching survey response trigger a warning.
  - *Why:* avoids silent data loss and makes join problems visible without
    changing the current complete-data flow.

## Definitions and units

- **Analysis population:** customers with purchases in the analysis year (2021
  main, 2022 check). The 165 survey respondents with no 2021 purchases (159 in
  2022) are excluded from the customer-level outputs.
  - *Why:* the project compares annual order rates to reported frequency using
    transaction data; a respondent with no recorded transactions cannot be
    reliably distinguished from missing activity or an inactive account. This
    is documented as a limitation rather than imputed as zero orders.
- **Item counts and prices:** features stay item-row based (`items_per_order`,
  `avg_item_price`, `sd_item_price`, `pct_cheap_items`), while
  `order_spend = price * quantity`.
  - *Why:* this preserves the original proposal/column schema and low-ticket
    item-row interpretation. `mean_item_price` in `orders` is therefore the
    average unit price per item row, not total spend divided by item rows;
    quantity-weighted item counts are not used.
- **Order rate denominator:** `orders_per_month = n_orders / 12`, assuming each
  selected year covers a full calendar year.
- **Underestimator boundary:** strict `orders_per_month > reported_upper`.
  Exact boundary values such as `5.0` are conservatively not underestimators
  (13 customers in 2021); `">10 times per month"` has no upper bound and remains
  `NA`.
  - *Why:* “Less than 5” has an upper edge of 5, and treating equality as
    exceeding the bracket would overstate underestimation. The open-ended
    `>10` bracket cannot be bounded from above, so it is excluded by design
    (372 `NA` outcomes in 2021; 377 in 2022) rather than guessed.

## Modelling and interpretation choices

- **Factor analysis:** two varimax factors with regression scores, fit on
  complete feature rows, matching the course lab approach; 77.5% of variance is
  explained on 2021 data. Factor signs/order are arbitrary and factor labels are
  treated as dimension labels, not fixed economic claims.
- **K-means choice:** K = 3 is kept for interpretability and continuity with the
  original analysis, while WCSS and mean silhouette widths for K = 2..5 are
  printed. On 2021 data, K = 2 silhouette (0.488) is slightly higher than
  K = 3 (0.475), so K = 3 is explicitly an interpretability choice rather than a
  uniquely optimal clustering.
- **Classification threshold table:** descriptive on the single test split
  only, not used to select a cutoff.
  - *Why:* positive cases are a small minority; at threshold 0.5 both models
    predict all `No` (accuracy 0.91, sensitivity 0). Presenting lower cutoffs as
    exploratory diagnostics avoids pretending the test set selected a deployed
    threshold and keeps the student-level single-split scope.
- **2022 check:** `06_robustness.R` is a descriptive 2022 order-rate/prevalence
  check using the same fixed 2021 self-report; it does not refit the `04`/`05`
  models.
  - *Why:* the survey has no timestamp (D007), so 2022 orders are compared to a
    report that may describe 2021 habits. Annual rates are directionally
    similar (2021 8.8% vs 2022 6.5% defined underestimators), but the check is
    not full model robustness; transition counts, Cohen's kappa, and
    persistence are reported alongside the dominant same-status percentage.
- **Out of scope:** decision trees/random forests, the proposal's overspending
  outcome, and the solo-account + solo-household regression model are
  intentionally not implemented.
  - *Why:* agreed simplification to keep the pipeline focused on the
    authoritative six scripts and student-level scope; documented so the
    narrower analysis is not mistaken for an oversight.
