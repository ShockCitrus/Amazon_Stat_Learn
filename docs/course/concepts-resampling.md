# Concepts — Resampling and performance evaluation (Ch2)

Core question: how do we estimate how well a model predicts **new**
observations, and how uncertain is an estimate computed from one sample?

## Train/test error and overfitting

- Training error (apparent error) is optimistically biased because the model
  was fitted on those same observations.
- Test error (new observations) first decreases as model complexity increases,
  then increases: too simple → underfitting (high bias); too flexible →
  overfitting (high variance).
- **Parameters** are estimated during fitting (e.g. \(\hat\beta_0,\dots,\hat\beta_d\)).
  **Hyperparameters** control the learning procedure and are not estimated by
  the usual fit (e.g. polynomial degree \(d\), \(k\) in k-NN, tree depth,
  \(\lambda\)); choose them by out-of-sample performance, never training error.

## Bias–variance decomposition

For a new observation at \(x_0\):

\[
E\big[(y_0-\hat f(x_0))^2\big]
= \underbrace{\sigma^2}_{\text{irreducible}}
+ \underbrace{\big[\text{Bias}\,\hat f(x_0)\big]^2}_{\text{bias}^2}
+ \underbrace{\text{Var}\,\hat f(x_0)}_{\text{variance}}.
\]

- Irreducible error \(\sigma^2\): random noise that cannot be predicted from \(x_0\).
- Bias: systematic error from the learning procedure missing the true relationship.
- Variance: how much \(\hat f(x_0)\) changes across training samples.
- More flexible models: lower bias, higher variance. The best predictive model
  balances the two, not the most flexible one.

## Classification performance

Confusion matrix: TP, TN, FP, FN (choose positive class explicitly).

| Metric | Definition | Note |
|---|---|---|
| Accuracy | \((TP+TN)/n\) | misleading under class imbalance |
| Error rate | \(1-\) accuracy | |
| Precision (PPV) | \(TP/(TP+FP)\) | reliability of positive predictions |
| Recall / sensitivity / TPR | \(TP/(TP+FN)\) | ability to find positives |
| Specificity / TNR | \(TN/(TN+FP)\) | ability to find negatives |
| F1 | \(2\cdot precision\cdot recall/(precision+recall)\) | balance of precision/recall |

Class imbalance illustration: a rarer positive class can make an all-negative
classifier look highly accurate while recall is 0. Use precision/recall/F1,
sensitivity/specificity, ROC/PR curves, or cost-based evaluation.

## Validation set and repeated splits

- Randomly split development data into training and validation (commonly
  80/20); fit on training, evaluate on validation. The validation error is one
  estimate; with a small validation set it varies a lot across splits.
- **Repeated random splits** repeat split → refit → evaluate \(B\) times; the
  mean estimates expected validation error and the spread shows split
  variability. Comparing models must use the **same splits**.
- Keep a separate final test set untouched until the end.

## Cross-validation

- **LOOCV**: for each \(i=1,\dots,n\), fit on all observations except \(i\),
  predict \(y_i\); average the errors. \(n\) fits; each training set has
  \(n-1\) observations. Low bias (almost all data used) but high variance and
  expensive; special case of k-fold with \(k=n\).
- **k-fold CV**: randomly partition observations into \(k\) folds; for each
  fold fit on the other \(k-1\) folds and evaluate on the held-out fold; average
  the \(k\) fold errors. \(k=5\) or \(10\) typical. Every observation is used
  for validation once; training sets overlap heavily; CV estimate itself has
  variance. LOOCV and k-fold estimate the same unknown prediction error.
- Use CV within the training data for model comparison and hyperparameter
  tuning; **all preprocessing that learns from data (e.g. scaling) must be fit
  inside each fold** to avoid leakage.

## Bootstrap

- Approximate the sampling distribution of an estimator by resampling the
  observed data **with replacement**, same size \(n\), and recomputing the
  statistic \(B\) times.
- Bootstrap SE = `sd()` of replicates; percentile CI = `quantile()` at
  \(\alpha/2\) and \(1-\alpha/2\). Larger \(B\) gives more stable resampling
  approximations (e.g. \(B=2000\)–\(10000\)).
- Out-of-bag (OOB) fraction: probability an observation is never selected is
  \((1-1/n)^n \to e^{-1}\approx 0.368\) (~37%). Those OOB observations can be
  used to estimate prediction error (as in bagging/random forests).
- CV vs bootstrap: CV estimates out-of-sample prediction error (resamples
  without replacement into folds); bootstrap approximates sampling
  distribution / uncertainty (resamples with replacement; used for SE, CI,
  bias). The bootstrap is not simply "more CV": its training samples overlap
  heavily, so training on bootstrap and testing on the same data is overfit;
  OOB is the natural test analogue. For uncertainty of an estimator, bootstrap
  the entire estimation procedure.

## Practical workflow (Ch2)

1. Reserve a test set untouched during model development.
2. Use remaining training data to fit candidate models.
3. Use cross-validation within training data to compare models and tune
   hyperparameters.
4. Select the final learning procedure and refit on all training data.
5. Evaluate the final model **once** on the untouched test set.
- When the goal is sampling uncertainty of an estimator, bootstrap the
  estimation procedure.

## Pitfalls

- Using the test set for tuning/model selection.
- Comparing models on different data splits.
- Using a metric that hides performance on the class that matters (e.g.
  accuracy under imbalance).
- Treating a CV/bootstrap estimate as exact; it still depends on the observed
  sample and resampling scheme.
- Thinking resampling creates new information: it only extracts more use from
  the available sample.

## Code mapping (`Code-20261219/`)

| Concept | Script constructs |
|---|---|
| overfitting / train vs test RMSE | `01_regression_overfitting.R`: polynomials on train, `train_RMSE`/`test_RMSE`, U-shaped test curve |
| metrics + imbalance | `00_setup.R` `classification_metrics()`; `02_classification_metrics.R` all-negative classifier illustration |
| validation split | `sample(seq_len(nrow(dat)), size = 0.20*nrow(dat))`, `train[-id, ]`, `test[id, ]` |
| repeated splits | `03_validation_and_repeated_splits.R` nested loops + histograms |
| LOOCV / k-fold / CV tuning | `04_cv_examples.R`: `loocv_error()`, `cv_error()`, `cv_degree()`, `sample(rep(seq_len(k), length.out = n))` |
| bootstrap mean, coefficient, OOB | `05_bootstrap_mean.R`, `06_bootstrap_coefficient.R`, `07_bootstrap_oob.R` |
| full workflow | `08_workflow.R` |
