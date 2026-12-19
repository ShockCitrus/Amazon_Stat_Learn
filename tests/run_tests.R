# Run all tests/test_*.R and stop at the first failure (exit status 1).
# Run from the repository root: Rscript tests/run_tests.R
# Runs every tests/test_*.R in this directory; helpers.R is not a test.

# ==== Setup ====
test_dir <- dirname(sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE)[1]))
files <- list.files(test_dir, pattern = "^test_.*[.]R$", full.names = TRUE)
if (length(files) == 0) stop("no tests/test_*.R files found in ", test_dir)

# ==== Run each test in a separate Rscript process ====
for (f in sort(files)) {
  cat("\n=====", basename(f), "=====\n")
  status <- system2("Rscript", f)
  if (status != 0) {
    cat("FAILED:", basename(f), "(exit", status, ")\n")
    quit(status = 1L)
  }
}

cat(sprintf("\nall %d test file(s) passed\n", length(files)))
