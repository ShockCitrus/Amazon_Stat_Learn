# Example case study — customer churn (Ch4)

Source: `Context/Churn case study.html` and linked solution HTML
(`CustomerChurnCaseStudy_Solution`). Telco customer-churn case study from
Ch4; the solution page is a worked script (content below).

## Data and business framing

- IBM Watson Telco Customer Churn dataset: **7,043 customers × 21 columns**;
  target `Churn` (`No`/`Yes`), ~26.6% yes (class imbalance).
- Features: customer id, gender, senior citizen, partner/dependents, tenure,
  phone/internet services, online security/backup/device protection/tech
  support/streaming TV/movies, contract, paperless billing, payment method,
  monthly charges, total charges.
- Business framing: reducing churn is valuable; accuracy is not enough —
  errors have different costs (retention incentive vs lost customer value).
- Solution loads `tidyverse`, `skimr`, `forcats`, `VIM`, `GGally`, `MASS`,
  `caret`, `randomForest`, `gbm`, `neuralnet`, `pROC`, `rpart`, `rpart.plot`.
  (Example-project packages.)

## Workflow in the solution

1. **Explore**: `skimr` summaries, missingness (`TotalCharges` has 11 NAs,
   0.16%), convert character/numeric, recode `"No internet service"` →
   `"No"` for service columns, descriptive plots by Churn (numeric vs
   categorical; categorical vs categorical) and note correlated/redundant
   features to skip.
2. **Split**: `createDataPartition(Churn, p = 0.80, list = FALSE)` → 5,627
   train / 1,405 test. All descriptive analysis uses training only; test held
   out.
3. **Benchmark — penalised logistic regression**:
   `train(Churn ~ ., method = "glmnet", family = "binomial",
   trControl = trainControl(method = "cv", number = 5),
   tuneGrid = expand.grid(alpha = seq(0, 1, by = 0.1), lambda = seq(0, 0.1,
   by = 0.02)))` (5-fold CV grid over ridge/lasso mixing). Evaluated with
   `confusionMatrix` on test (~80% accuracy, Kappa ~0.46); variable
   importance; **ROC curve** and **AUC** (`pROC::roc`, plot ROC by groups such
   as `SeniorCitizen`); chose a **threshold ~0.3** from ROC to reduce false
   negatives: confusion matrix changes (sensitivity ~0.77, specificity ~0.75).
4. **Cost-sensitive learning**:
   - constant per-customer unit costs `cost.unit <- c(0, 100, 500, 140)` for
     TN/FP/FN/TP (retention incentive cost = 100 for false positive; losing a
     churner costs 500 for false negative; TP saves 140).
   - Naive all-negative business cost vs benchmark cost `sum(CM * cost.unit) /
     sum(CM)` (~78.2 EUR/customer; savings ~20 EUR/customer vs naive).
   - custom `EconomicCost` function passed as a metric to `caret::trainControl`
     (`summaryFunction = EconomicCost`, `maximize = FALSE`) to tune models
     directly for expected cost.
   - **threshold optimisation**: evaluate costs over thresholds / probability
     cut-offs; choose cost-minimising threshold (values ~0.2–0.3) and refit
     final predictions.
5. **Risk learning**: not all customers have equal value. Define annual money
   at risk:
   `Risk.customer.year = testing$MonthlyCharges * lrProb[, 2] * 12`
   (churn probability × annual charges); histogram; focus on customers with
   money at risk > 500 EUR (~20% of customers); list highest-risk customers.
6. **Machine-learning tools** (caret / base):
   - **Decision tree** `rpart(Churn ~ ., data = train, method = "class",
     control = rpart.control(cp = ..., maxdepth = ...))`; inspect CP table
     (`printcp`), prune via complexity parameter; visualise with
     `rpart.plot`; evaluate cost/confusion matrix; tune `cp` via `caret`
     (`method = "rpart"`, 5-fold CV, grid cp).
   - **Random forest** `randomForest(Churn ~ ., data = train, ntree = 500,
     cutoff = c(...))`; OOB error trace vs `ntree` (stabilises ~27–28%);
     variable importance; predict; cost. Caret tuning `method = "rf"` over
     `mtry` with 5-fold CV and custom `EconomicCost` metric; compare test cost.
   - **Gradient boosting** with `gbm` (`distribution = "bernoulli"`,
     `cv.folds = 5`, tune `n.trees`, `interaction.depth`, `shrinkage`,
     `n.minobsinnode`); `gbm.perf` to pick number of trees; predict
     probabilities at chosen threshold, cost. Also caret `method = "gbm"`
     with grid; note tuning grid is expensive.
   - **xgb / other** mentioned as optional; solution focuses on rpart, RF,
     gbm. **Subsampling** section: `trainControl(sampling = "down"/"up"/
     "smote"/"rose")` in caret; retrain RF with sampling and compare cost.
   - **Basic ensembles**: combine predicted probabilities of several models
     (`mode`/average) to form an ensemble prediction and compute cost; compare
     with individual models.
   - Final comparison: logistic/penalised logistic benchmark (~76.9 EUR),
     rpart (~75.9 / 90.7), RF (~81.3/81.7), gbm/tuned boosting (~77.7 →
     ~75.4 EUR), sampling/ensemble similar (~79.8/76.1). Improvements are
     marginal — benchmark remains strong and interpretable. Business impact
     scales: ~20 EUR/customer savings × 100,000 customers.

## Content takeaways

- The **metric must match the business objective**: accuracy alone hides the
  cost of false negatives; use ROC threshold selection, cost matrix, custom
  cost metric, and money-at-risk prioritisation.
- **Threshold selection is separate from model fitting**: fitted probabilities
  + operational decision rule.
- **Class imbalance and unequal costs are different problems**: imbalance
  affects evaluation/fitting; costs determine the decision threshold.
- **Model comparison must use held-out data with the same metric**; tree
  ensembles can help but gains may be small relative to a well-tuned
  interpretable benchmark, and tuning has real computational cost.
- Shows practical **caret** tuning workflow (resampling, custom summary
  metric, preprocessing, variable importance) — useful as content reference,
  not as repo code style (the repository follows course-lab base R scope).
