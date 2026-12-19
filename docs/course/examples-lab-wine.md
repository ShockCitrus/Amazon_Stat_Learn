# Lab case study — wine (factor analysis, clustering, classification)

Source: S2, `wine_case_study.html` ("Computer Lab: Factor Analysis, Clustering
and Classification"), stored in the global `r-course-scope` materials folder.
Course lab handout using one dataset for three learning tasks.

## Data and purpose

- UCI Wine dataset (`wine.csv` in the lab): **178 observations × 14 columns** —
  `Class` (3 cultivars: Cultivar 1 n=59, Cultivar 2 n=71, Cultivar 3 n=48) and
  13 numeric chemical measurements (Alcohol, MalicAcid, Ash, Alcalinity,
  Magnesium, TotalPhenols, Flavanoids, NonflavanoidPhenols, Proanthocyanins,
  ColorIntensity, Hue, OD280_OD315, Proline).
- Predictors are on very different scales (e.g. Proline ~ hundreds–thousands vs
  other variables ~ units) and correlated. **Class labels are hidden during
  factor analysis and clustering** and used only later for interpretation and
  classification.
- Three tasks:
  1. **Factor analysis** — a few latent factors explain common covariance.
  2. **Clustering** — discover groups without labels.
  3. **Classification** — predict known cultivar labels for new observations.

## Factor analysis

- Standardise the 13 measurements; maximum-likelihood factor analysis with
  **3 factors** and **varimax rotation** (`factanal(..., factors = 3, rotation =
  "varimax", scores = "regression")`).
- 3-factor model explains **58.4% cumulative variance** (SS loadings 4.01, 2.28,
  1.30); uniquenesses per variable; likelihood-ratio test of sufficiency
  rejects 3 factors (p very small) — note for interpretation/limitations.
- Rotated loadings interpretation:
  - Factor 1: TotalPhenols 0.824, Flavanoids 0.928, OD280_OD315 0.864, Hue 0.654,
    Proanthocyanins 0.622, NonflavanoidPhenols −0.533, MalicAcid −0.470 →
    phenolic/flavonoid character.
  - Factor 2: Alcohol 0.779, ColorIntensity 0.748, Proline 0.688, Ash 0.629 (and
    some TotalPhenols/Flavanoids) → intensity/body.
  - Factor 3: Alcalinity 0.856, Ash 0.629 → mineral/ash dimension.
- Compare unrotated (rotation = `"none"`) vs varimax: rotation spreads loadings
  to make factors simpler and more interpretable, but represents the same
  covariance structure; sign of each factor is arbitrary.
- Factor scores saved for later use (regression method).

## Clustering (labels hidden)

- **K-means** on all 13 standardised variables; choose K from elbow plot of
  within-cluster sum of squares (WSS) — plausible elbow at **K = 3**; K=3
  cluster sizes 51, 62, 65. PCA of the standardised data is used only to
  *visualise* clusters in 2D (clustering itself uses all 13 variables).
- **Silhouette analysis**: average silhouette width **0.285** for K=3 (cluster
  averages ~0.35, 0.34, 0.18; some negative individual widths). Compare K=4/K=5:
  more clusters produce smaller groups but not necessarily better-separated
  ones; negative silhouette observations are poorly assigned.
- **PAM (K-medoids)** K=3: medoids are observed points, robust to outliers;
  compare cluster sizes and PCA projection with K-means. 2D PCA plot is only a
  view, not the clustering space.
- **Kernel K-means**: custom Gaussian/RBF kernel
  `K(x_i, x_j) = exp(-gamma * ||x_i - x_j||^2)`; gamma derived from median
  pairwise distance; multiple random initialisations, keep best kernel
  objective; allows non-spherical/non-linear cluster boundaries.
- **Hierarchical clustering**: complete and average linkage dendrograms, cut
  with `cutree(k = 3)`. Complete linkage gives 69/58/51 clusters; average
  linkage gives 174/3/1 (chaining problem) — linkage rule matters.
- **Compare with true cultivars** (only now): crosstabs show:
  - K-means recovers Cultivar 1 and 3 well but merges much of Cultivar 2 with
    Cultivar 3 (only 3 of 71 Cultivar 2 in its own cluster).
  - PAM recovers Cultivar 1 (59/59) and Cultivar 3 (48/48), Cultivar 2 split
    55/15/1.
  - Kernel K-means similar to PAM (Cultivar 1 and 3 nearly perfect, Cultivar 2
    split).
  - Hierarchical complete linkage mixes cultivars more (Cultivar 1: 51/8;
    Cultivar 2: 18/50/3; Cultivar 3: 48/0/0).
  Cluster numbering is arbitrary; agreement with labels is descriptive, not
  proof of universal correctness.
- **Gaussian mixture model** (3 components, `Mclust`): soft posterior
  membership probabilities; BIC selects a model (VVE, 3 comps; clustering table
  56/73/49); identify observations with ambiguous ~0.5/0.5 probabilities.

## Classification (labels used, train/test split)

- Hold out a test set first (e.g. 80/20 stratified split); standardisation
  should in principle be computed on the training set only (the lab notes this
  nuance). Evaluate all classifiers on the same test set.
- **QDA**: separate covariance per class; test accuracy **0.933**; posterior
  probabilities; confusion matrix shows class-specific errors.
- **LDA**: common covariance, fewer parameters; test accuracy **0.978**;
  better than QDA on this test split (simpler model generalises better);
  discriminant coordinates give supervised low-dimensional plot (contrast with
  unsupervised PCA/FA).
- **Naive Bayes**: conditional-independence assumption given class; violated
  here because chemical predictors are correlated; still test accuracy **0.956**;
  posterior probabilities available.
- **Regularised discriminant analysis (RDA, `klaR`)**: compromise between LDA
  and QDA; regularises covariance estimates; tuning parameters would be chosen
  by cross-validation; test accuracy **0.978**.
- **k-NN**: standardise predictors (distance-based); choose k by CV on training
  data (tuning curve; selected k=21 in lab); test accuracy **0.978**; small k =
  flexible/high variance, large k = smooth/high bias.
- **Metrics**: confusion matrix; accuracy and error rate; per-class precision,
  recall (sensitivity), specificity; compare class-specific performance and
  errors. Overall test accuracies: LDA, RDA, k-NN (k=21) 0.978; Naive Bayes
  0.956; QDA 0.933.
- **Caution**: ranking on one train/test split is not definitive; a more
  reliable estimate needs repeated splits/CV. Final discussion: one dataset
  supports unsupervised structure discovery (FA, clustering) and supervised
  prediction; performance depends on representation, assumptions, tuning and
  evaluation design.
