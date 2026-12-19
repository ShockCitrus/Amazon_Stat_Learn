# Lab case study — Iris (classification and regression)

Source: S3, `iris_case_study_students.html` ("Probability and Data Analysis -
Computer Lab 3", supervised learning: classification and regression), stored
in the global `r-course-scope` materials folder. Course lab handout; R syntax
lives in the global skill.

## Data

- Iris (`iris_lab.csv`): **150 flowers × 5 columns** — 4 numeric measurements
  (`Sepal.Length`, `Sepal.Width`, `Petal.Length`, `Petal.Width`) and `Species`
  (setosa, versicolor, virginica; 50 each).
- Classification uses `Species` as response; regression later predicts
  `Sepal.Length` from the other measurements.
- **Binary classification example** uses only versicolor vs virginica
  (setosa excluded), with predictors `Sepal.Length` and `Sepal.Width`.

## Classification workflow

### Logistic regression and thresholds

- Binary logistic `glm(Y ~ ..., family = binomial)`; coefficients are changes
  in **log-odds**, `exp(coef)` gives odds ratios (interpret holding other
  predictors fixed).
- Convert predicted probabilities to class using threshold 0.5; confusion
  matrix and metrics: accuracy, sensitivity/recall, specificity, precision, F1.
- Vary thresholds (e.g. 0.3/0.5/0.7): lowering threshold increases sensitivity
  and decreases specificity; no single threshold optimises all measures.
- **ROC curve** (TPR vs FPR across thresholds) and **AUC** approximated by
  trapezoidal rule; AUC ~0.5 = no ranking ability, ~1 = strong separation;
  threshold-free comparison of classifiers.
- **Precision–recall curve**: precision vs recall across thresholds; more
  informative than ROC when positive class is rare; lowering threshold raises
  recall but can lower precision.
- **Multinomial logistic regression** (`multinom`) for all three species: choose
  a reference class; model log-odds of each other class relative to reference.
- **Class imbalance and unequal costs**: majority-class prediction can have
  high accuracy but zero minority recall; cost-sensitive threshold
  `threshold = cost_FP / (cost_FP + cost_FN)` (the lab gives an example where a
  false negative costs 4× a false positive → threshold 0.2, lower than 0.5).

### Trees, bagging, random forests, boosting

- **Decision tree** (`rpart`, method `"class"`, default Gini impurity): Gini at
  node = `1 - sum(p_g^2)` (0 = pure, 0.5 = binary equal mix); split chosen by
  weighted impurity reduction. Example uses same two predictors and same
  train/test split as logistic regression.
- **Complexity parameter (CP)**: controls minimum improvement needed to retain
  a split; grow a large tree first (small CP), then inspect `printcp` /
  `plotcp` (`rel error` vs CV `xerror` ± `xstd`). **1-SE rule** chooses the
  simplest tree whose CV error is within one SE of the minimum; `prune(tree,
  cp = best_cp)`. Pruned tree test accuracy 0.65 (with only two predictors).
- **Bagging** (`randomForest` with all predictors available at each split; here
  `mtry = 2`, `ntree = 300`): bootstrap samples of size n, tree per sample,
  majority vote. Approximately **63%** of observations appear in a bootstrap
  sample, leaving ~**37% out-of-bag (OOB)**; OOB error is an internal estimate
  of out-of-sample error. OOB error stabilises as trees are added; adding trees
  after stabilisation helps little. Test accuracy 0.65.
- **Random forest**: adds random subset of predictors at each split
  (`mtry` smaller, here `mtry = 1`), decorrelating trees and reducing variance
  further; trade-off: too small `mtry` makes individual trees less accurate.
  Reports OOB error and predictor importance (`importance`, `varImpPlot`);
  importance is predictive, not causal. Test accuracy 0.65.
- **Gradient boosting** (`gbm`, `distribution = "bernoulli"`, `n.trees = 150`,
  `interaction.depth = 2`, `shrinkage = 0.05`, `n.minobsinnode = 5`,
  `cv.folds = 5`): trees fitted sequentially to reduce remaining errors;
  learning rate controls contribution per tree; use `gbm.perf(method = "cv")`
  to choose number of trees (selected 22). Predict probabilities, threshold
  0.5. Test accuracy 0.70.
- **Comparison**: logistic regression 0.70, decision tree 0.55, bagging 0.65,
  random forest 0.65, gradient boosting 0.70. Highest accuracy on one split is
  not proof of best classifier in general.

## Regression workflow

- **OLS** (`lm(Sepal.Length ~ Sepal.Width + Petal.Length + Petal.Width)`):
  coefficients interpreted as change in response per unit increase holding
  other predictors fixed; `confint`; residuals vs fitted and diagnostic plots;
  test-set metrics **MSE, RMSE, MAE, R²** (R² = 1 − SSE/SST).
- **Model selection** (with quadratic and interaction terms from the 3
  predictors): best subset selection (`regsubsets`, compares adj R², BIC, AIC);
  forward selection from null model; backward selection from full model
  (`step`). Greedy vs exhaustive; adj R²/AIC/BIC penalise complexity; smallest
  AIC/BIC need not minimise test error.
- **Train/validation/test discipline**: final test set untouched until the end;
  validation/CV used for candidate models and tuning.
- **Regularisation** on standardised predictors (`glmnet` + 10-fold CV):
  - Ridge (L2, `alpha = 0`): shrinks coefficients toward zero; λ via
    `cv.glmnet`; `lambda.min` vs `lambda.1se` (1-SE rule).
  - Lasso (L1, `alpha = 1`): can set coefficients exactly to zero → variable
    selection.
  - Elastic net (`0 < alpha < 1`): mixes L1/L2; repeat CV over candidate alpha
    values; select smallest CV error. Test-selected model evaluated once.
- **k-NN regression**: standardise; predict mean response of k nearest training
  points; tune k by CV on training data (selected k=5); small k flexible/high
  variance, large k smooth/high bias; k = n predicts global mean. Test RMSE
  0.420.
- **Regression trees** (`rpart`, method `"anova"`, `printcp`/`plotcp`, prune
  with CV error) and **tree ensembles**: random forest regression averages
  tree predictions (`importance`, `varImpPlot`); gradient boosting (Gaussian
  distribution; sequential residual fitting, learning rate). Final test RMSE:
  OLS 0.361, Ridge 0.384, Lasso 0.363, Elastic net 0.362, k-NN(k=5) 0.420,
  pruned regression tree 0.384, random forest / gradient boosting ~0.34–0.38
  (best methods on this split shown in the lab table).
- Common principle: **model fitting, model selection and final performance
  assessment are distinct steps**; generalization matters, not training fit.

## Takeaways

- Same dataset can be used for classification and regression; methods range
  from strong structural assumptions (logistic, LDA/OLS/ridge/lasso) to weak
  assumptions (k-NN, trees/ensembles).
- Tuning parameters (tree CP, k, λ, learning rate, number of trees) must be set
  from training/validation data, never final test data.
- Cost-sensitive thresholds and PR curves matter when classes are imbalanced or
  error costs differ.
- Model comparison on a single held-out split is indicative only.
