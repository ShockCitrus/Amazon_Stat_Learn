# Static consistency checks for docs, reports and scripts (no data, no packages).
# Run from the repository root: Rscript tests/test_consistency.R
# Files that are missing in another checkout are skipped with a message.

# ==== Setup ====
test_dir <- dirname(sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE)[1]))
source(file.path(test_dir, "helpers.R"))
root <- normalizePath(file.path(test_dir, ".."))

read_text <- function(...) {
  path <- file.path(root, ...)
  if (!file.exists(path)) {
    cat("SKIP:", file.path(...), "not found\n")
    return(NULL)
  }
  readLines(path, warn = FALSE)
}

# ==== Root *.R scripts ====
scripts <- list.files(root, pattern = "\\.R$", full.names = FALSE)
check("root R scripts found", length(scripts) > 0)

# ============================================================
# No duplicated adjacent non-empty lines in report/*.md
# ============================================================
report_dir <- file.path(root, "report")
reports <- if (dir.exists(report_dir)) list.files(report_dir, pattern = "\\.md$") else character(0)
check("report/*.md found", length(reports) > 0)
for (f in reports) {
  lines <- trimws(read_text("report", f))
  lines <- lines[nzchar(lines)]
  dup <- if (length(lines) > 1) which(lines[-length(lines)] == lines[-1]) else integer(0)
  check(sprintf("%s: no duplicated adjacent lines", f), length(dup) == 0)
}

# ============================================================
# docs/script-map.md mentions every root script
# ============================================================
script_map <- read_text("docs", "script-map.md")
if (!is.null(script_map)) {
  for (s in scripts) {
    check(sprintf("script-map.md mentions %s", s),
          any(grepl(s, script_map, fixed = TRUE)))
  }
}

# ============================================================
# D015: first header line names Part I / Part II
# merge_datasets.R (shared) and run_all.R (orchestrator) are exceptions.
# ============================================================
part_exceptions <- c("merge_datasets.R", "run_all.R")
for (s in setdiff(scripts, part_exceptions)) {
  lines <- read_text(s)
  check(sprintf("%s: header names Part I or Part II", s),
        !is.null(lines) && grepl("Part (I|II)", lines[2]))
}

# ============================================================
# run_all.R stage order matches README, script-map and report appendix
# ============================================================
run_all <- read_text("run_all.R")
if (!is.null(run_all)) {
  # Each stage is one run_stage("script[, args]") call; parse it to its
  # script name and optional year argument.
  calls <- grep("^run_stage\\(\"", run_all, value = TRUE)
  got <- sub("^run_stage\\(\"([^\"]*)\"(?:, ?\"([^\"]*)\")?\\).*$", "\\1 \\2", calls)
  got <- trimws(got)
  expected <- c("01_build_dataset.R 2021", "02_features.R 2021", "03_clustering.R 2021",
                "04_classification.R 2021", "05_regression.R 2021",
                "01_build_dataset.R 2022", "06_robustness.R")
  check("run_all.R: stage order is 01-05 2021, 01 2022, 06",
        identical(got, expected))

  # Text docs must describe the same order.
  # - README: "01-05 for 2021, 01 for 2022, then 06"
  # - script-map: "`01`-`05` for 2021, `01` for 2022, then `06`"
  # - final_report.md / final_report_5p.md: "01`-`05` for 2021, `01` for 2022, then `06`"
  readme <- read_text("README.md")
  if (!is.null(readme)) {
    check("README: run_all.R order text",
          any(grepl("01-05 for 2021, 01 for 2022, then 06", readme, fixed = TRUE)))
  }
  if (!is.null(script_map)) {
    map_text <- paste(script_map, collapse = " ")
    check("script-map: run_all.R order text",
          grepl("`01`-`05` for 2021, `01` for 2022, then `06`", map_text, fixed = TRUE))
  }
  final <- read_text("report", "final_report.md")
  if (!is.null(final)) {
    check("final_report: run_all.R appendix text",
          any(grepl("`01`-`05` for 2021, `01` for 2022, then `06`", final, fixed = TRUE)))
  }
  final_5p <- read_text("report", "final_report_5p.md")
  if (!is.null(final_5p)) {
    check("final_report_5p: run_all.R order text",
          any(grepl("`01`-`05` for 2021, `01` for 2022, then `06`", final_5p, fixed = TRUE)))
  }
}

# ============================================================
# No data.table / fread in R code (D016)
# data.table mention in a comment explaining the ban is allowed; a call is not.
# ============================================================
for (s in scripts) {
  code <- read_text(s)
  if (is.null(code)) next
  uses <- grepl("data\\.table::|fread\\(|library\\(data\\.table\\)|require\\(data\\.table\\)", code)
  check(sprintf("%s: no data.table/fread call", s), !any(uses))
}

# ============================================================
# write.csv( calls include row.names = FALSE
# ============================================================
write_calls <- function(lines) {
  # Join the code and slice each write.csv(...) call by parenthesis balance.
  code <- paste(lines, collapse = "\n")
  starts <- gregexpr("write\\.csv\\(", code)[[1]]
  calls <- character(0)
  for (pos in starts) {
    # Start at the "(" and stop where the call's parentheses balance.
    chars <- strsplit(substring(code, pos + 9L), "")[[1]]
    depth <- 0
    end <- length(chars)
    for (k in seq_along(chars)) {
      if (chars[k] == "(") depth <- depth + 1
      if (chars[k] == ")") depth <- depth - 1
      if (depth == 0) { end <- k; break }
    }
    calls <- c(calls, paste0("write.csv(", paste(chars[seq_len(end)], collapse = "")))
  }
  calls
}

# run_all.R only runs stages; it contains no write.csv call of its own.
for (s in setdiff(scripts, "run_all.R")) {
  code <- read_text(s)
  if (is.null(code)) next
  calls <- write_calls(code)
  check(sprintf("%s: has write.csv calls to check", s), length(calls) > 0)
  bad <- calls[!grepl("row\\.names\\s*=\\s*FALSE", calls)]
  if (length(bad) > 0) {
    cat("  missing row.names = FALSE:\n",
        paste0("    ", gsub("\n", " ", bad), "\n"), sep = "")
  }
  check(sprintf("%s: every write.csv has row.names = FALSE", s), length(bad) == 0)
}

# ============================================================
# All pipeline figures use ggplot2 (D032), not base graphics.
# Device setup (png/dev.off) and print(ggplot) remain allowed.
# ============================================================
base_graphics_call <- paste0(
  "\\b(plot|plot\\.[A-Za-z]+|plotcp|barplot|boxplot|hist|image|pairs|abline|",
  "grid|legend|par|text|mtext|title|axis|box|polygon|segments|arrows|rect|",
  "varImpPlot|dotchart|lines|points|curve|matplot|mosaicplot|stripchart|",
  "coplot|persp|contour)\\s*\\("
)
for (s in scripts) {
  code <- read_text(s)
  if (is.null(code)) next
  code <- code[!grepl("^\\s*#", code)]
  check(sprintf("%s: no base-graphics calls", s),
        !any(grepl(base_graphics_call, code)))
}
for (s in c("03_clustering.R", "04_classification.R", "05_regression.R", "07_explore.R")) {
  code <- read_text(s)
  if (is.null(code)) next
  check(sprintf("%s: uses ggplot2 figures", s), any(grepl("ggplot\\(", code)))
}

# ============================================================
# Report metric tables: no NaN or Inf cells
# ============================================================
for (f in reports) {
  lines <- read_text("report", f)
  table_rows <- lines[grepl("^\\s*\\|", lines)]
  check(sprintf("%s: no NaN cells in tables", f), !any(grepl("\\bNaN\\b", table_rows)))
  check(sprintf("%s: no Inf cells in tables", f), !any(grepl("\\bInf\\b", table_rows)))
}

finish()
