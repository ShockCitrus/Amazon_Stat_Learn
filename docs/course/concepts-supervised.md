# Concepts — Supervised learning / classification (Ch4)

## Problem and losses

- Response \(Y\in\{1,\dots,G\}\) (classes); training data
  \(\{(x_i,y_i)\}_{i=1}^n\); learn a rule assigning a new \(x\) to a class.
- Probabilistic classifiers estimate \(p_g(x)=P(Y=g\mid X=x)\); probabilities
  express uncertainty, not just labels.
- **0–1 loss**: \(L(y,\hat y)=1\{y\neq\hat y\}\). **Risk**
  \(R(f)=E[L(Y,f(X))]=P(Y\neq f(X))\). Bayes classifier assigns the class with
  largest conditional probability \(P(Y=g\mid X=x)\); achieves smallest possible
  error (Bayes risk). In practice true probabilities are unknown, so we estimate
  them.
- Out-of-sample evaluation is essential; training error is optimistic.
  Use validation/ CV/ final test set.

## Generative models (via Bayes' theorem)

\(P(Y=g\mid X=x)\propto \pi_g f_g(x)\), where \(\pi_g=P(Y=g)\) prior and
\(f_g\) class-conditional density.

- **QDA**: \(X\mid Y=g\sim N_p(\mu_g,\Sigma_g)\) — separate covariance per
  class. Quadratic decision boundary; many parameters
  (\(G\) covariance matrices); flexible, needs enough observations per class;
  suffers if Gaussian assumption poor.
- **LDA**: common covariance \(\Sigma_1=\dots=\Sigma_G=\Sigma\). Linear
  decision boundary; reduces parameter count/variance vs QDA; with equal
  priors assigns to class with smallest Mahalanobis distance to class mean
  using pooled \(\Sigma\). More restrictive; may have bias if covariances truly
  differ, but often better with limited data.
- **Naïve Bayes**: assumes predictors are conditionally independent given
  class: \(f_g(x)=\prod_{j=1}^p f_{gj}(x_j)\). Gaussian NB uses
  class-specific diagonal covariance. Very fast, few parameters, scales to
  high dimensions and mixed predictor types (Gaussian, multinomial, Bernoulli);
  independence assumption often unrealistic and posterior probabilities can be
  unreliable, yet classification can still work.
- **Regularized discriminant analysis**: shrink each \(\Sigma_g\) toward
  pooled \(\Sigma_W\) (\(\lambda\): \(0=\) QDA, \(1=\) LDA) and shrink
  off-diagonal covariances toward diagonal (\(\alpha\)); both tuned by CV.

## Logistic regression (direct conditional model)

- Binary \(Y\in\{0,1\}\), \(p(x)=P(Y=1\mid X=x)\). Model log-odds linearly:
  \[
  \operatorname{logit} p(x)=\log\frac{p(x)}{1-p(x)}=\beta_0+\beta^\top x,
  \qquad p(x)=\frac{1}{1+e^{-(\beta_0+\beta^\top x)}}.
  \]
- Odds \(=p/(1-p)\); odds ratio \(e^{\beta_j}\) for one-unit increase in \(x_j\)
  holding others fixed. No distributional model for \(X\mid Y\) required.
  Fitted by maximum likelihood (numerical optimization).
- Decision rule: predict class 1 if \(p(x)\ge t\). Under 0–1 loss with equal
  costs, \(t=1/2\) ⇔ \(\hat\beta_0+\hat\beta^\top x\ge0\). Threshold should be
  chosen for costs/objective, not always 0.5.
- LDA and logistic regression have same linear-log-odds form but different
  assumptions/estimation.
- **Multinomial logistic**: \(G-1\) log-odds equations vs reference class 0;
  \(e^{\beta_{gj}}\) multiplicative change in odds of class \(g\) vs class 0.
- **Ordinal logistic**: exploits ordered categories; proportional-odds model
  \(\operatorname{logit} P(Y\le g\mid x)=\alpha_g-\beta^\top x\),
  \(g=1,\dots,G-1\).

## Classification performance

- Confusion matrix; empirical error/accuracy; sensitivity/recall/TPR, specificity/TNR,
  precision/PPV, F1. Which matters depends on application (missing a positive vs
  false alarm).
- **ROC curve**: TPR vs FPR as threshold \(t\) varies; diagonal = random;
  **AUC** = probability classifier ranks a random positive above a random
  negative; convenient overall discrimination summary, threshold-free.
- **Precision–recall (PR) curve**: precision vs recall across thresholds;
  especially informative when positive class is rare. Neither ROC nor PR picks
  the operational threshold.
- **Cost-sensitive decisions**: with costs \(C_{FP}, C_{FN}\), predict 1 when
  \(C_{FP}(1-p(x)) < C_{FN}p(x)\), i.e. \(p(x) > C_{FP}/(C_{FP}+C_{FN})\).
  If false negatives costlier, threshold \(<0.5\) (classify more positives).
- **Class imbalance vs unequal costs**: imbalance is a frequency issue
  (accuracy/precision/recall/PR affected; can weight/resample to help fitting);
  unequal costs are a decision issue (optimal threshold changes). Keep separate.
- **Probability model vs decision rule**: fitted probabilities express
  uncertainty; threshold turns them into actions.

## Non-parametric methods

- **k-NN classification**: choose distance (Euclidean, Manhattan, Mahalanobis);
  find \(k\) nearest training points \(N_k(x)\); estimate
  \(\hat p_g(x)=\frac1k\sum_{i\in N_k(x)}1\{y_i=g\}\); predict argmax.
  Standardise predictors because scale dominates distance. Small \(k\) = local,
  flexible, low bias/high variance; large \(k\) = smoother, higher bias/lower
  variance; \(k=n\) predicts majority class. Tune \(k\) by CV. Suffers from
  curse of dimensionality (distances lose meaning as \(p\) grows).

## Trees and ensembles

- **Decision tree classification**: recursively partition predictor space into
  regions; within each terminal node predict majority class / class proportions.
  Splits chosen to maximise purity using **Gini impurity**
  \(1-\sum_g \hat p_{mg}^2\) (or entropy/deviance); lower Gini = purer.
  No scaling needed; captures nonlinearity/interactions; interpretable; single
  tree high variance.
- **Pruning / complexity control**: pre-pruning (stop early: max depth,
  minimum observations in node/split, minimum improvement) or post-pruning
  (grow large tree, prune using cost-complexity criterion \(\alpha\) chosen by
  CV, e.g. 1-SE rule; `printcp`, `plotcp`).
- **Bagging**: fit deep trees to \(B\) bootstrap samples, aggregate by majority
  vote/average. Reduces variance of unstable trees; trees are correlated
  because many share top splits. **OOB error**: for each observation average
  predictions from trees where it was out-of-bag (~37% of trees); gives
  approximate test error without separate validation.
- **Random forest**: bagging + at each split choose from a random subset of
  \(m\) predictors (typically \(m\approx\sqrt{p}\) for classification, \(p/3\)
  for regression; tune `mtry`). Decorrelates trees → better ensemble;
  OOB error and variable importance; less interpretable but strong and robust.
- **Boosting**: additive sequential ensemble of weak learners, each focusing on
  errors of current ensemble.
  - **AdaBoost** (classification): weighted training samples; weights of
    misclassified observations increase, correctly classified decrease; each weak
    classifier gets weight based on accuracy; final weighted vote. Can overfit
    with too many rounds/noisy data; tune iterations.
  - **Gradient boosting** (general loss): fit weak learner (often shallow tree)
    to negative gradient / pseudo-residuals of loss at current prediction;
    update \(F_m(x)=F_{m-1}(x)+\eta h_m(x)\). For squared error, fit to
    residuals. Tune number of trees \(M\), tree depth, learning rate \(\eta\),
    subsampling/regularization by validation/CV. Strong performance; sequential
    (less parallel), more tuning, overfit risk.

## Model selection view and comparison

Workflow: training data → candidate models (assumptions, flexibility, tuning
parameters) → validation/CV to choose model and tuning parameters → refit on all
training data → evaluate once on untouched test set. Choose by out-of-sample
performance using a metric aligned with the goal; there is no universally best
classifier. Compare candidates on held-out data with accuracy, sensitivity/
specificity, AUC, log-loss/calibration, cost, interpretability, available data.

| Method | Structure | Strength | Limitation |
|---|---|---|---|
| Logistic regression | linear log-odds | interpretable probabilities | linear log-odds |
| LDA | Gaussian, common covariance | stable, multi-class | Gaussian/covariance assumptions |
| QDA | Gaussian, class covariances | flexible nonlinear boundaries | many parameters |
| Naïve Bayes | conditional independence | simple, scalable | independence assumption |
| k-NN | local neighborhoods | flexible nonlinear | curse of dimensionality |
| Decision tree | recursive partitions | interpretable nonlinear | high variance |
| Random forest | randomized ensemble | stable, strong | less interpretable |
| Gradient boosting | sequential corrections | strong predictive | careful tuning |

## Code mapping

- `glm(..., family = binomial)` for logistic; `multinom()` from `nnet` for
  multinomial; `lda`/`qda` (`MASS`), `naiveBayes` (`e1071`), `rda` (`klaR`),
  `class::knn`; `rpart(method = "class")`, `randomForest`, `gbm`.
- Metrics, ROC and PR curves are coded by hand in the course labs (confusion
  matrix, thresholds loop, ROC/AUC); example projects use `caret`/`pROC`.
