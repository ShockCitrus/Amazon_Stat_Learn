#!/usr/bin/env Rscript
# Part I (proposal, confirmatory) — orchestrate stages 01-06 from the repo root.
# Purpose: run the Part I pipeline in order. Part II is exploratory and separate
# (`Rscript 07_explore.R`).
#
# Usage: Rscript run_all.R
# Needs local survey.csv and amazon-purchases.csv; each stage writes an
# intermediate .csv (run from the repository root so the stages find them).
#
# Scope note: outside the labs: `system2` (run each stage).

run_stage <- function(script, args = character(0)) {
  cat("\n==>", script, paste(args, collapse = " "), "\n")
  status <- system2("Rscript", c(script, args))
  if (status != 0) stop(paste("stage failed:", script))
}

# ==== Part I stages ====
run_stage("01_build_dataset.R", "2021")
run_stage("02_features.R", "2021")
run_stage("03_clustering.R", "2021")
run_stage("04_classification.R", "2021")
run_stage("05_regression.R", "2021")
run_stage("01_build_dataset.R", "2022")
run_stage("06_robustness.R")
cat("\nPart I pipeline finished. For the exploratory Part II, run: Rscript 07_explore.R\n")
