# Tiny check helpers for tests/*.R (base R only, no test framework).
# Usage: at the top of a test script (needs Rscript, not source()):
#   test_dir <- dirname(sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE)[1]))
#   source(file.path(test_dir, "helpers.R"))

# ==== Minimal check helper ====
failures <- 0L

check <- function(label, ok) {
  ok <- isTRUE(ok)
  if (ok) {
    cat("PASS:", label, "\n")
  } else {
    cat("FAIL:", label, "\n")
    failures <<- failures + 1L
  }
}

check_equal <- function(label, actual, expected) {
  same <- length(actual) == length(expected) &&
    all((is.na(actual) & is.na(expected)) | (!is.na(actual) & !is.na(expected) & actual == expected))
  if (!isTRUE(same)) {
    cat("  actual  :", paste(format(actual), collapse = ", "), "\n")
    cat("  expected:", paste(format(expected), collapse = ", "), "\n")
  }
  check(label, same)
}

# Print a summary and exit non-zero if anything failed.
finish <- function() {
  cat(sprintf("\n%s in %s\n",
              if (failures == 0L) "ALL PASS" else paste(failures, "FAILURE(S)"),
              sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE)[1])))
  if (failures > 0L) quit(status = 1L)
}
