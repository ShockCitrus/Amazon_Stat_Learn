# Example project — airline passenger satisfaction (Project 1)

Source: `Context/Statistical Learning Project 1.html` (with code/plot lines
visible in `hw1_example1.html`; same analysis). Two-author course project.
Focus below is the statistical content and workflow, not the report formatting.

## Data and cleaning

- Airline passenger satisfaction survey: **25,976 rows × 25 columns** at load;
  target `satisfaction` (satisfied vs neutral/dissatisfied).
- Dropped uninformative columns (`X`, `id`), renamed variables to `snake_case`
  (`gender`, `customer`, `age`, `travel_type`, `class`, `distance`, `wifi`,
  `convenient_time`, `online_booking`, `gate_location`, `refreshments`,
  `online_boarding`, `seat`, `entertainment`, `onboard_service`, `leg_room`,
  `baggage`, `check_in`, `inflight_service`, `cleanliness`, `departure_delay`,
  `arrival_delay`).
- Checked category spellings, fixed `"disloyal Customer"` → `"Disloyal
  Customer"`, checked duplicates (none), converted categoricals to factors.
- **Missing values**: 83 rows missing `arrival_delay` (0.32%) → `na.omit()`
  drops them; checked no other NAs.
- **Feature engineering**: binary target `satisfaction_bin`; `total_delay =
  departure_delay + arrival_delay`; binary `was_delayed`; age groups.
- **Outliers**: visualised, compared 3-sigma rule vs IQR on standardised
  numerics, removed 3-sigma outliers, compared distributions before/after.
  (Note: outlier removal in student projects is a modelling choice; document it
  and justify it rather than removing routinely.)

## Exploratory analysis and tests

- Correlation matrix (`corrplot`) and correlations with target; removed target
  from predictors; boxplots/density plots/bar charts vs satisfaction.
- **Chi-square** for categorical vs target (gender, travel type, class,
  customer type); **one-way ANOVA** for numeric vs target (age, distance, wifi,
  seat, total delay). Summary table of p-values and significance at 0.05.
  Results: gender not significant; travel type, class, customer type, age,
  distance, wifi, seat, total delay significant.

## PCA

- 14 numeric service-rating variables standardised (`scale`), then
  `prcomp(..., center = TRUE, scale. = TRUE)`.
- Chose **3 components** from scree/cumulative variance: ~**60%** explained;
  used `fviz_eig`, biplot coloured by satisfaction, loadings plots, and 3D
  scatter (`plotly`) of PC1–PC3.

## Classification models

Train/test split **70/30** using `caret::createDataPartition` on
`satisfaction_bin`; encoded factors; compared 5 models on test accuracy:

1. Logistic regression `glm(satisfaction_bin ~ ., family = binomial(link =
   "logit"))` — baseline, interpretable coefficients.
2. Ridge `cv.glmnet(x_train, y_train, alpha = 0, family = "binomial")`
   (and lasso `alpha = 1`) on `model.matrix(~ . - 1)`, predicted at
   `lambda.min`; compared coefficients.
3. Decision tree `rpart(satisfaction_bin ~ ., method = "class")`; plotted tree.
4. Random forest `randomForest(as.factor(satisfaction_bin) ~ ., ntree = 500)`;
   variable-importance plot and confusion-matrix heatmap.
- Test accuracy barplot: **random forest best at 93.78%**, justified as
  capturing nonlinearities/interactions through bagging/ensembles; logistic
  baseline ~84.5%.

## Resampling and bias–variance

- **10-fold CV** via `caret::trainControl(method = "cv", number = 10)` +
  `train(method = "glm"/"rf")`: CV accuracy ~84.3% (logistic) vs ~93.9% (RF).
- **Bootstrap** of logistic accuracy: wrote `boot_fn_logit(data, indices)` and
  used `boot(data, statistic, R = 500)` + `boot.ci(type = "perc")`; plotted
  bootstrap accuracy distribution (narrow interval around ~84%).
- **Bias–variance MSE decomposition**: fixed representative profile, true
  value taken as mean satisfaction, predicted probability from B=200 bootstrap
  refits (`glm` and `randomForest`); computed bias² = (mean prediction −
  true value)², variance = `var(predictions)`, MSE = mean squared difference;
  compared logistic (low variance, small bias²) vs RF (higher variance).
  Note this is a simplified classroom illustration (binary outcome with
  probability predictions and mean outcome as "truth"), not a rigorous
  general decomposition.

## Factor analysis

- Same 14 service variables (`na.omit`); fit `factanal` for 2,3,4,5 factors
  with `rotation = "none"` initially; used likelihood-ratio test of
  sufficiency and Kaiser criterion (eigenvalues of `cor(fa_data)` > 1) to
  choose **4 factors**; 4-factor model explains ~57% cumulative variance.
- Final: `factanal(fa_data, factors = 4, rotation = "varimax", scores =
  "Bartlett")`; checked covariance reconstruction
  \(\hat\Sigma = LL^\top + \Psi\) with `all.equal` and
  communality + uniqueness = 1; barplots of rotated loadings.
- Interpreted factors: F1 "On-board Comfort & Experience" (refreshments, seat,
  entertainment, cleanliness); F2 "Staff Service, Comfort & Handling"
  (onboard_service, leg_room, baggage, inflight_service); F3 "Digital &
  Airport Convenience" (wifi, convenient_time, online_booking,
  gate_location); F4 "Online Services" (online_boarding, wifi; correlated
  with F3). Saved regression/Bartlett factor scores for clustering.

## Clustering

- Scaled original service ratings; **sampled 5,000 rows** for distance-matrix
  memory on ~26k rows. Determined K via silhouette, WSS/elbow and gap
  statistic (`fviz_nbclust`), suggesting 2–4; chose **K = 3** for K-means
  (original/PCA) and **K = 4** for FA scores.
- Compared **K-means** (`nstart = 500`/`1000`), **PAM** (`eclust`), and
  hierarchical clustering (`hclust(dist, method = "ward.D2")`, dendrograms,
  `rect.hclust`), on original, PCA (3 PCs) and FA (4 factors) data; barplots
  of cluster centres/loadings to interpret profiles.
- **Gaussian mixture / EM** via `mclust::Mclust(scale(sample_data))`; BIC
  model-selection plot; visually less clear on original data.
- **Stability/comparison**: average silhouette width per method
  (K-means on PCA best, ~0.27), pairwise **Adjusted Rand Index** matrix
  between clusterings (strongest agreement ~0.32 between methods capturing
  similar structure); concluded PCA K-means clustering was most cohesive.

## Content takeaways / lessons

- Full end-to-end supervised + unsupervised workflow on one tabular dataset:
  clean → engineer → test associations → reduce dimension (PCA/FA) →
  compare models on held-out data → resample (CV/bootstrap) → cluster →
  stability check.
- Clear separation of **model vs evaluation**: test set used for model
  comparison, CV/bootstrap for generalisation/uncertainty.
- Good example of comparing linear baseline / regularised / tree / ensemble
  and checking consistency between PCA, FA and clustering structure.
- Use its analysis content as a template for structure, but keep repo code in
  course-lab scope: `caret`, `factoextra`, `plotly`, `rpart.plot`, `boot::boot`,
  `psych`, `corrplot` are example-project packages, not lab defaults.
