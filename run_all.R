#!/usr/bin/env Rscript
# Run the Part I (proposal, confirmatory) pipeline in order from the repository
# root. Part II is exploratory and is run separately with `Rscript 07_explore.R`.
#
# Usage:
#   Rscript run_all.R
#
# Requires local survey.csv and amazon-purchases.csv (gitignored). Each stage
# writes local CSVs (gitignored by *.csv) and report figures under
# report/figures/; 06 prints the 2022 robustness comparison.

run_stage <- function(script, args = character(0)) {
  cat("\n==>", script, paste(args, collapse = " "), "\n")
  status <- system2("Rscript", c(script, args))
  if (status != 0) stop(paste("stage failed:", script))
}

run_stage("01_build_dataset.R", "2021")
run_stage("02_features.R", "2021")
run_stage("03_clustering.R", "2021")
run_stage("04_classification.R", "2021")
run_stage("05_regression.R", "2021")
run_stage("01_build_dataset.R", "2022")
run_stage("06_robustness.R")
cat("\nPart I pipeline finished. For the exploratory Part II, run: Rscript 07_explore.R\n")
