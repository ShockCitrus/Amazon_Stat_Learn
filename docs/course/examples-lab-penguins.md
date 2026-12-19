# Lab case study — Palmer penguins (resampling + PCA)

Source: S1, `penguins_case_study.html` ("Case Study: Exploring Penguin Data
with Resampling and PCA"), stored in the global `r-course-scope` materials
folder. Course lab handout; code conventions are in the global skill, this note
records the analysis content and workflow.

## Data and purpose

- Palmer Penguins (`palmerpenguins::penguins`): **344 penguins × 8 variables**
  (`species`, `island`, `bill_length_mm`, `bill_depth_mm`,
  `flipper_length_mm`, `body_mass_g`, `sex`, `year`).
- Three ideas combined in one workflow: exploratory data analysis and missing
  data handling, bootstrap resampling for uncertainty, and PCA for dimension
  reduction. Aim is a workflow from raw data to insight, not a complex model.

## Preprocessing and visualisation

- **Missing values** (`colSums(is.na())`): 2 each in the four body measurements,
  11 in `sex`, none in `species`/`island`/`year`. Missingness matters differently
  depending on the analysis (e.g. complete cases needed for PCA).
- **Counts**: species Adelie 152, Chinstrap 68, Gentoo 124; islands Biscoe 168,
  Dream 124, Torgersen 52; sex female 165, male 168, NA 11.
- **Univariate**: histogram of body mass (binwidth 250); boxplot of body mass
  by species — Gentoo clearly larger, substantial spread within/between
  groups; visible overlap between species.
- **Relationships**: flipper length vs body mass coloured by species, with
  linear smooth (strong positive association; species separate along it); bill
  length vs bill depth coloured by species (species cluster in distinct
  regions). Scatterplots motivate dimension reduction and classification.
- **Correlation matrix** of the four size measurements:
  `cor(size_data, use = "pairwise.complete.obs")`. Strongest correlation
  flipper length–body mass (0.871); bill length–flipper (0.656); bill
  length–body mass (0.595); bill depth is negatively correlated with flipper
  length (−0.584) and body mass (−0.472). This motivates PCA.

## Bootstrap resampling

- Target statistic: mean body mass of Gentoo penguins (`n` ~ 123 complete
  cases) = **5076.016 g**.
- One bootstrap sample: sample with replacement, **same size** as original.
- Bootstrap distribution: `B = 2000` replicate means (`set.seed`, `sample(...,
  replace = TRUE)` inside `replicate`); histogram centred near the sample mean.
- **Bootstrap SE** = SD of replicate means = **45.22 g**; **95% percentile CI**
  = **[4986.58, 5163.87] g** (`quantile` of replicates). Confidence comes from
  the bootstrap distribution approximating the sampling distribution, assuming
  the observed sample is representative of the population.
- **Two-group comparison**: observed difference
  `mean(Gentoo) − mean(Adelie)` = **1375.35 g**. Separate bootstrap resampling
  within each group, subtract means per replicate; histogram shows 0 far from
  the central distribution → strong evidence of a positive difference.
  Resampling quantifies uncertainty in the difference without a closed-form SE.

## Principal component analysis

- Complete cases for the four size measurements (342 rows); standardise because
  measurements have different scales (`prcomp(center = TRUE, scale. = TRUE)`).
- Variance explained: PC1 **68.84%**, PC2 **19.31%**, PC3 **9.13%**, PC4
  **2.71%**; cumulative 68.8%, 88.2%, 97.3%, 100%. Two PCs retain >80%.
- Loadings:
  - PC1: flipper length 0.576, body mass 0.548, bill length 0.455, bill depth
    −0.400 → overall body size.
  - PC2: bill depth −0.798, bill length −0.597, flipper/mass ≈ 0 → bill shape.
  - Signs of components are arbitrary; PC3/PC4 capture remaining structure.
- Scores plotted PC1 vs PC2 coloured by species: species form fairly distinct
  groups (Adelie low PC1, Gentoo high PC1, Chinstrap intermediate/shape
  differences); PCA makes the separation easier to see than in 4D.
- Final questions emphasise interpreting PC1/PC2 biologically, what is lost in
  two components, and using plots/evidence rather than output alone.

## Takeaways

- Bootstrap replaces analytic formulas for SE/CI and for differences; same-size
  resampling with replacement is central.
- Check missingness before choosing complete-case analysis; standardise before
  PCA; base component count on cumulative variance / interpretability.
- Correlated variables can be summarised by a few uncorrelated components.
