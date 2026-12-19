# Concepts — Unsupervised learning (Ch3)

## Principal component analysis (PCA)

- **Objective**: represent multivariate data with fewer new variables
  (principal components) while retaining as much variation as possible.
  Components are linear combinations constructed to successively maximise
  explained variance. Useful when original variables are correlated; descriptive
  dimension reduction (no probability distribution needed).
- **Pre-processing**: centre each variable (subtract its sample mean); commonly
  standardise to unit variance when variables have different units/scales.
- **Math**: for sample covariance (or correlation) matrix \(S\), eigenvector
  \(a_j\) with eigenvalue \(\lambda_j\) gives component \(Z_j = a_j^\top X\);
  \(S a_1 = \lambda_1 a_1\) for the first component, then subsequent components
  maximise remaining variance subject to orthogonality. \(\mathrm{Var}(Z_j)=\lambda_j\);
  total variance \(=\sum_j \lambda_j\) (for correlation data, sum \(=p\)).
  Explained variance proportion \(=\lambda_j/\sum \lambda\).
- Components are uncorrelated; unique up to sign when eigenvalues are distinct.
- **Choosing how many components**: scree plot (elbow), cumulative explained
  variance threshold, Kaiser criterion (\(\lambda>1\) for standardised data).
  Keep enough for the desired variance/interpretability, not an automatic rule.
- **Loadings** = component weights/eigenvectors (`rotation`); **scores** = data
  projected onto components (`x`); biplot shows both.

## Factor analysis (FA)

- **Motivation**: statistical model for latent structure; explain common
  variation among observed variables through \(r\) unobserved latent factors.
  Unlike PCA (descriptive, total variance), FA is a model and separates shared
  from unique variance.
- **Model** (standardised/centred variables):
  \[
  X = L F + \epsilon,\qquad \mathrm{Cov}(X)=\Sigma = L L^\top + \Psi,
  \]
  with \(L\) (\(p\times r\)) loadings, \(F\sim(0,I_r)\) common factors,
  \(\Psi=\mathrm{diag}(\psi_1,\dots,\psi_p)\) uniquenesses. Factor model
  assumes \(\mathrm{Cov}(F,\epsilon)=0\).
- For variable \(j\): \(\mathrm{Var}(X_j)=h_j^2+\psi_j\), where **communality**
  \(h_j^2=\sum_k \ell_{jk}^2\) is variance explained by common factors and
  **uniqueness** \(\psi_j\) is specific variance (+ error).
- **Number of factors**: compare \(r\); fit/index, scree/Kaiser, residual
  check; too many → Heywood cases/unstable.
- **Rotation**: loadings are not unique (any orthogonal rotation gives same
  fit). **Varimax** encourages a simple structure (each factor has some large
  loadings and many near-zero ones) to aid interpretation; rotated solution
  still orthogonal.
- **Estimation**: maximum likelihood or principal-component/principal-factor
  methods; MLE gives test of \(r\) factors. Different estimation may weight
  variables differently given uniquenesses.
- **Factor scores**: estimate latent factor values for each observation
  (e.g. regression / Thomson method); used downstream (e.g. clustering).

## Distance / dissimilarity

- Clustering needs proximity; common choices: Euclidean, Manhattan,
  Minkowski, Mahalanobis; for mixed data Gower distance; correlation-based
  dissimilarity for profiles.
- **Scaling** important: variables with larger scale dominate Euclidean
  distance. Standardisation usually needed. Choice of distance defines
  similarity and can change results.

## Clustering

Partition observations into homogeneous groups: high within-cluster
similarity, low between-cluster similarity. Unsupervised: no labels, number of
clusters may be unknown. Clustering is inherently **subjective** — depends on
variables, scaling, distance, algorithm, \(K\).

### K-means

- Partition into \(K\) clusters by minimising within-cluster sum of squares:
  \[
  \sum_{k=1}^K \sum_{x_i\in C_k} \lVert x_i-\mu_k\rVert^2.
  \]
- Iterative algorithm (assign to nearest centroid → update centroids); finds a
  local optimum; result depends on initial centroids → run with many random
  starts (`nstart`).
- Requires numeric variables; clusters assumed roughly compact and spherical;
  sensitive to outliers.
- **Choosing K**: run for \(K=2,3,\dots\), plot within-cluster SS (elbow);
  also silhouette, gap statistic. Elbow is a heuristic.
- Standardise variables; examine cluster sizes/profiles and stability.

### K-medoids (PAM)

- Like K-means but each cluster centre is an observed point (medoid); can use
  general dissimilarity matrices (Euclidean, Manhattan, etc.), robust to
  outliers; more computationally expensive.

### Kernel K-means

- Map data implicitly to higher-dimensional feature space via a kernel
  \(K(x_i,x_j)\), run K-means there to capture non-linear/non-convex clusters.
- Needs \(n\times n\) kernel matrix: construction \(O(n^2)\) kernel evaluations
  and memory \(O(n^2)\); per iteration roughly \(O(nKp)\) operations after
  kernelization. Result depends strongly on kernel and its parameters; large
  \(n\) makes the \(n^2\) matrix the main limitation.

### Hierarchical clustering

- Builds a hierarchy of nested clusters; no need to fix \(K\) first.
- Agglomerative: start with each observation as a cluster; repeatedly merge
  the pair with smallest inter-cluster dissimilarity; record merges in a
  **dendrogram**. Height of merge = dissimilarity/linkage value. Cut the
  dendrogram to obtain clusters (`cutree`).
- **Linkage** defines cluster dissimilarity:
  - single: closest pair of points;
  - complete: farthest pair;
  - average: average distance over all pairs;
  - **Ward**: merge pair that minimises the increase in within-cluster
    variance (variance-based, Euclidean).
- Single linkage can chain; complete/average/Ward produce different shapes;
  sensitive to outliers and scaling; \(O(n^2)\) memory/time for full
  dissimilarity matrix.

### Model-based clustering / Gaussian mixtures (GMM)

- Represent data as mixture of \(G\) multivariate Gaussians:
  \[
  f(x)=\sum_{g=1}^G \pi_g\,\phi(x;\mu_g,\Sigma_g).
  \]
- Each cluster has its own mean and covariance; covariance parameterisations
  (spherical, diagonal, full, equal/unequal across groups) are flexible.
- Fitted by **EM algorithm** (expectation of latent cluster membership →
  maximisation of mixture likelihood); can converge to local optima; BIC
  commonly used to select number of components/model (clusters can be
  non-spherical, overlapping, varying sizes).
- Provides soft posterior membership probabilities; model-based, unlike
  distance-based K-means/hierarchical.

## Validation / robustness of clustering

- No ground truth: judge clustering by internal coherence
  (**silhouette**: cohesion within cluster vs separation from nearest other
  cluster; higher is better), interpretability, and **stability**.
- Stability: check whether assignments/interpretation survive changes in
  observations, distance, variables, algorithm, scaling, \(K\). Compare
  partitions with **Adjusted Rand Index (ARI)** (1 identical, 0 chance-level
  agreement) and silhouette averages.
- Clusters may be final objects or intermediate features for prediction.
- In high dimensions, noisy/irrelevant variables degrade distances (curse of
  dimensionality); PCA/FA can denoise/dimension-reduce before clustering, but
  check that interpretation is preserved.

## Code mapping (labs/example)

- `prcomp(..., center = TRUE, scale. = TRUE)`; `pca$sdev`, `$rotation`, `$x`.
- `factanal(data, factors = r, rotation = "varimax"/"none", scores = "regression")`;
  loadings \(\times\) uniqueness/communality calculations.
- `kmeans(X, centers = K, nstart = ...)`, `pam(...)`, `hclust(dist(X), method = "ward.D2")`,
  `cutree(...)`, `Mclust(...)`, `silhouette(...)`, elbow/silhouette/gap plots.
- Example projects add `factoextra` (`fviz_nbclust`, `fviz_pca_*`) and custom
  kernel K-means; those are example-project helpers, not lab defaults.
