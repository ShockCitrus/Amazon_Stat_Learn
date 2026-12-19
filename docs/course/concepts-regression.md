# Concepts — Regression and prediction (Ch5)

## Linear regression and OLS

- Model \(Y = f(X)+\epsilon\), \(f(X)=E[Y\mid X]\), noise \(\epsilon\) with
  mean 0. **Signal + noise**; no method can predict the noise component.
- OLS model \(Y=\beta_0+\beta^\top X+\epsilon\); estimated coefficients minimise
  residual sum of squares:
  \[
  RSS(\beta_0,\beta)=\sum_{i=1}^n (y_i-\beta_0-\beta^\top x_i)^2.
  \]
  Solution in matrix form \(\hat\beta=(X^\top X)^{-1}X^\top y\) if \(X^\top X\)
  is invertible. Fitted value \(\hat y_i\), residual \(e_i=y_i-\hat y_i\).
- Interpreting \(\hat\beta_j\): holding other predictors fixed, one-unit
  increase in \(x_j\) changes predicted \(y\) by \(\hat\beta_j\).
- **Assumptions**: linearity in predictors/coefficients, independent errors
  (or appropriate correlation structure), homoscedasticity (constant error
  variance), no perfect collinearity; normality is **not** required to compute
  OLS estimates — it is an extra assumption for inference/finite-sample tests.
- **Linearity means linear in coefficients**: transformations
  (\(X_j^2\), \(\log X_j\), interactions \(X_jX_k\)) are allowed and still linear
  models, but must be specified by the modeller.
- **High dimensionality / collinearity**: when predictors are many or strongly
  correlated, \(X^\top X\) is near-singular; individual coefficients unstable,
  standard errors inflated, variance of predictions high. Predictors containing
  redundant information make separate effects hard to identify.

## Model fit and complexity criteria

- \(R^2 = 1 - \sum(y_i-\hat y_i)^2/\sum(y_i-\bar y)^2\): fraction of variance
  explained; adding predictors never decreases \(R^2\), so not a valid model
  comparison criterion alone.
- **Adjusted \(R^2\)**:
  \[
  \bar R^2 = 1 - \frac{\sum(y_i-\hat y_i)^2}{\sum(y_i-\bar y)^2}\frac{n-1}{n-p-1}.
  \]
  Increases only if RSS reduction outweighs added predictor; larger is better.
- **AIC** \(=n\log(RSS/n)+2k\) and **BIC** \(=n\log(RSS/n)+k\log n\)
  (up to constants); smaller is better; BIC penalises complexity more strongly
  (for \(n>e^2\approx7.4\), \(\log n>2\)) and tends to choose smaller models.
  They combine training fit with complexity penalty (in-sample criteria).
- **Validation / CV**: direct estimate of out-of-sample prediction error. Split
  development data into training/validation or k-fold CV; fit candidate models
  on training part, evaluate MSE/RMSE on validation part; choose model with
  smallest validation error. Repeat random validation splits \(R\) times and
  average; validation split cheaper, CV uses data more efficiently when data
  are limited; keep final test set untouched.

## Subset selection

- Candidate subsets \(S\subseteq\{1,\dots,p\}\); fit model on each subset; score
  by adjusted \(R^2\), AIC, BIC, or CV. **Best subset selection** evaluates all
  \(2^p\) subsets (exact but infeasible for large \(p\)).
- **Forward stepwise**: start from empty model, add predictor giving best
  improvement at each step; greedy, may miss best subset; at most
  \(1+p(p+1)/2\) models (including null).
- **Backward stepwise**: start from full model, remove predictor causing
  smallest worsening; greedy; needs \(n>p\); approximate.
- Stepwise/subset selection useful for simpler interpretable models but
  unstable with correlated predictors and can overfit if criterion is in-sample
  without validation.

## Regularisation: ridge, lasso, elastic net

- Penalise coefficients to control complexity and stabilise estimation:
  \[
  \hat\beta^{\text{ridge}} = \arg\min_\beta\; RSS(\beta)+\lambda\sum_j\beta_j^2,
  \]
  \[
  \hat\beta^{\text{lasso}} = \arg\min_\beta\; RSS(\beta)+\lambda\sum_j|\beta_j|.
  \]
- **Ridge** (L2): shrinks coefficients toward zero, never exactly zero; closed
  form \(\hat\beta=(X^\top X+\lambda I)^{-1}X^\top y\) (usually exclude
  intercept from penalty); helps collinearity/high dimensionality (bias-variance
  trade-off; can have smaller MSE than OLS despite bias). \(\lambda\downarrow\)
  → OLS; \(\lambda\uparrow\) → coefficients shrink toward 0.
- **Lasso** (L1): can set coefficients exactly to zero → sparse variable
  selection; unstable with strongly correlated predictors (picks arbitrarily).
- **Elastic net**: combines both penalties with mixing \(\alpha\);
  \(\alpha=0\) ridge, \(\alpha=1\) lasso, \(0<\alpha<1\) elastic net; adds
  stability of L2 with sparsity of L1. L1 aids sparsity, L2 stability with
  correlated predictors.
- **Choosing \(\lambda,\alpha\)**: hyperparameters; use grid + CV to minimise
  CV error (e.g. `cv.glmnet`); never training error. Standardise predictors
  before penalised regression.

| Approach | How complexity controlled | Notes |
|---|---|---|
| Subset selection | explicit subset search | interpretable; unstable/greedy |
| Ridge | shrink L2 | stable with correlated predictors; no variable selection |
| Lasso | shrink L1 | sparse; unstable with correlated predictors |
| Elastic net | L1+L2 | sparse + stable; two tuning parameters |

## Flexible regression

- **k-NN regression**: \(\hat f(x)=\frac1k\sum_{i\in N_k(x)} y_i\), average
  response of \(k\) nearest training points. Small \(k\): flexible, low
  bias/high variance; large \(k\): smooth, high bias/low variance; \(k=n\):
  global mean. Standardise predictors; choose \(k\) by validation/CV. Degrades
  in high dimensions (curse of dimensionality).
- **Regression trees**: recursively partition predictor space into regions
  \(R_1,\dots,R_T\); predict mean response in each region:
  \(\hat f(x)=\hat y_t\) for \(x\in R_t\). Choose splits minimising within-node
  RSS:
  \[
  \sum_{i:x_i\in R_L}(y_i-\bar y_{R_L})^2+
  \sum_{i:x_i\in R_R}(y_i-\bar y_{R_R})^2.
  \]
  Prune/control depth to avoid overfitting; interpretable nonlinear
  interactions; single tree high variance.
- **Regression ensembles**: bagging (average trees on bootstrap samples,
  OOB error), random forest (bootstrap trees + random predictor subset at each
  split; average), gradient boosting (sequential trees fit to residuals /
  negative gradient: \(r_i^{(m)}=y_i-F_{m-1}(x_i)\),
  \(F_m(x)=F_{m-1}(x)+\eta h_m(x)\)). Same trade-offs as classification;
  tune depth, \(m\), learning rate, number of trees; boosting strong but
  needs careful tuning.

## Practical comparison

| Method | Strength | Limitation |
|---|---|---|
| OLS | simple, interpretable | unstable with many/correlated predictors |
| Best subset / stepwise | simple selected subset | search unstable/greedy |
| Ridge | stable with correlated predictors | keeps all predictors |
| Lasso | sparse, interpretable | unstable with correlated predictors |
| Elastic net | sparsity + stability | extra tuning |
| k-NN | flexible, few assumptions | high-dimensional issues |
| Regression tree | interpretable nonlinear | high variance |
| Random forest | strong stable performance | less interpretable |
| Gradient boosting | strong predictive performance | careful tuning |

No universally best method: choice depends on data size, plausible structure,
number/collinearity of predictors, goal (prediction vs interpretation), and
out-of-sample performance.

## Practical regression workflow

1. Define prediction objective and appropriate loss/metric (MSE/RMSE/MAE).
2. Explore predictors and response.
3. Specify candidate modelling approaches.
4. Using training data, select variables, complexity and hyperparameters via
   validation/CV (not training error).
5. Refit selected model on all available training data.
6. Evaluate final predictive performance once on untouched test set.

Common thread: choose assumptions, complexity and hyperparameters using
out-of-sample predictive performance; the goal is generalisation, not best fit
to observed data.
