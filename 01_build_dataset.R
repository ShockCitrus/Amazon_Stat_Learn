# ==============================================================================
# Root Question: Is underestimating Amazon order frequency mainly caused by
# account sharing, or do solo shoppers also lose track when they buy low-priced
# everyday items—and does it lead to higher spend per order? (underestimating 
# is defined inside the pdf)
#
# Question 1: How do we measure true vs. self-reported order frequency
# cleanly for one year (2021)?
# We expect that grouping item rows by (customer, Order Date) and comparing actual
# monthly orders against each survey bracket will isolate well-defined
# underestimators without mixing multi-year habits.
# ==============================================================================

library(ggplot2)

# Default to 2021 (cleanest post-COVID year). To check another year, either pass
# it on the command line (`Rscript 01_build_dataset.R 2022`) or set `year <- 2022`
# before sourcing this script in an R session.
is_valid_year <- function(x) {
  is.numeric(x) && length(x) == 1 && !is.na(x) && is.finite(x) && x == floor(x)
}

cli_args <- commandArgs(trailingOnly = TRUE)
if (length(cli_args) >= 1) {
  parsed_year <- suppressWarnings(as.numeric(cli_args[1]))
  if (!is_valid_year(parsed_year)) {
    stop("Invalid year argument '", cli_args[1], "': expected a single whole integer year (e.g. 2021 or 2022)")
  }
  year <- as.integer(parsed_year)
} else if (!exists("year") || !is_valid_year(year)) {
  year <- 2021L
}
year <- as.integer(year)

# --- Process 1: How do we isolate one clean year of purchases? ----------------
# Read the raw files once and keep them in memory so switching years later is fast.
# check.names = FALSE keeps hyphens/spaces in survey headers; character prevents quote bugs.
purchases_path <- "amazon-purchases.csv"
survey_path <- "survey.csv"

if (!exists("purchases_raw") || !is.data.frame(purchases_raw)) {
  if (!file.exists(purchases_path)) {
    stop("Input file not found: ", purchases_path, " (run from the repository root containing the CSV)")
  }
  purchases_raw <- read.csv(
    purchases_path,
    check.names = FALSE,
    colClasses = "character",
    na.strings = character(0),
    comment.char = "",
    encoding = "UTF-8"
  )
}

if (!exists("survey") || !is.data.frame(survey)) {
  if (!file.exists(survey_path)) {
    stop("Input file not found: ", survey_path, " (run from the repository root containing the CSV)")
  }
  survey <- read.csv(
    survey_path,
    check.names = FALSE,
    colClasses = "character",
    na.strings = character(0),
    comment.char = "",
    encoding = "UTF-8"
  )
}

required_purchase_cols <- c(
  "Survey ResponseID", "Order Date", "Purchase Price Per Unit", "Quantity", "Category"
)
missing_purchase_cols <- setdiff(required_purchase_cols, names(purchases_raw))
if (length(missing_purchase_cols) > 0) {
  stop("amazon-purchases.csv is missing required column(s): ",
       paste(missing_purchase_cols, collapse = ", "))
}
if (!"Survey ResponseID" %in% names(survey)) {
  stop("survey.csv is missing required column: Survey ResponseID")
}

if (anyDuplicated(survey[["Survey ResponseID"]])) {
  warning("duplicate survey ids found; keeping the first row per customer")
  survey <- survey[!duplicated(survey[["Survey ResponseID"]]), ]
}

order_year <- substr(purchases_raw[["Order Date"]], 1, 4)
purchases <- purchases_raw[!is.na(order_year) & order_year == as.character(year), ]
if (nrow(purchases) == 0) {
  stop("No purchase rows found for year ", year, " in amazon-purchases.csv")
}

# Keep only the purchase columns used by 01 and 02; do not attach survey answers
# to every item row (survey answers are merged onto the customer summary below).
purchases <- purchases[, required_purchase_cols, drop = FALSE]
merged <- purchases

unmatched_rows <- !merged[["Survey ResponseID"]] %in% survey[["Survey ResponseID"]]
if (any(unmatched_rows)) {
  warning(sprintf(
    "%d purchase row(s) (%d unique customer(s)) have no matching survey response",
    sum(unmatched_rows), length(unique(merged[["Survey ResponseID"]][unmatched_rows]))
  ))
}

# --- Process 2: How many distinct orders does each customer actually place? ---
id <- merged[["Survey ResponseID"]]
order_date <- merged[["Order Date"]]
category <- merged[["Category"]]

n_items_tab <- table(id)

# Glue ID and date together so each day counts as 1 order even if multiple items were bought
uniq_date <- !duplicated(paste(id, order_date, sep = "|"))
n_orders_tab <- table(id[uniq_date])

has_cat <- !is.na(category) & category != ""
uniq_cat <- !duplicated(paste(id[has_cat], category[has_cat], sep = "|"))
n_cats_tab <- table(id[has_cat][uniq_cat])

items_summary <- data.frame(
  "Survey ResponseID" = names(n_items_tab),
  n_items = as.integer(n_items_tab),
  # Blank/missing Category is unknown, not zero variety, so customers with no
  # nonblank category rows keep n_categories = NA_integer_.
  n_categories = as.integer(n_cats_tab[names(n_items_tab)]),
  n_orders = as.integer(n_orders_tab[names(n_items_tab)]),
  check.names = FALSE,
  stringsAsFactors = FALSE
)

customers <- merge(items_summary, survey, by = "Survey ResponseID", all.x = TRUE, sort = FALSE)
customers$orders_per_month <- customers$n_orders / 12

# --- Process 3: Who qualifies as an underestimator vs. excluded (>10)? --------
# "More than 10 times per month" has no upper limit, so we leave it as NA.
# Exact boundary values (e.g. orders_per_month == 5.0) are conservatively treated
# as NOT exceeding the reported bracket upper edge (strict >).
reported_often <- customers[["Q-amazon-use-how-oft"]]
customers$reported_often <- reported_often
customers$reported_upper <- ifelse(
  reported_often == "Less than 5 times per month", 5,
  ifelse(reported_often == "5 - 10 times per month", 10, NA_real_)
)
customers$underestimator <- ifelse(
  is.na(customers$reported_upper),
  NA_integer_,
  as.integer(customers$orders_per_month > customers$reported_upper)
)

# Plot actual orders vs. the 5 and 10 cutoffs so we can visually see the underestimator tails
plot_df <- customers
plot_df$reported_often <- factor(
  plot_df$reported_often,
  levels = c("Less than 5 times per month", "5 - 10 times per month", "More than 10 times per month")
)

p_freq <- ggplot(plot_df, aes(x = orders_per_month)) +
  geom_histogram(binwidth = 0.5, boundary = 0, closed = "right", fill = "#4C78A8", color = "white") +
  geom_vline(data = data.frame(
    reported_often = factor(c("Less than 5 times per month", "5 - 10 times per month"),
                            levels = levels(plot_df$reported_often)),
    cutoff = c(5, 10)
  ), aes(xintercept = cutoff), linetype = "dashed", color = "#E45756", linewidth = 0.9) +
  facet_wrap(~ reported_often, ncol = 1, scales = "free_y") +
  coord_cartesian(xlim = c(0, 20)) +
  labs(
    title = paste("Actual monthly orders vs. self-reported frequency (", year, ")", sep = ""),
    subtitle = "Dashed red lines mark the upper bound where customers become underestimators",
    x = "Actual orders per month (n_orders / 12)",
    y = "Number of customers"
  ) +
  theme_minimal()
print(p_freq)

# --- Process 4: Which account-sharing, shock, and habit flags do we need? -----
# Blank/NA means the question was not answered -> NA_integer_ rather than 0.
solo_flag <- function(x) {
  out <- ifelse(!is.na(x) & x != "", as.integer(x == "1 (just me!)"), NA_integer_)
  as.integer(out)
}
customers$solo_account <- solo_flag(customers[["Q-amazon-use-howmany"]])
customers$solo_household <- solo_flag(customers[["Q-amazon-use-hh-size"]])

# Q-life-changes is multi-select (comma-separated labels); blank means none of
# the listed changes (3,384 of 5,027 survey rows are blank), and true NA stays NA.
life_changes <- customers[["Q-life-changes"]]
customers$lost_job <- ifelse(is.na(life_changes), NA_integer_, as.integer(grepl("Lost a job", life_changes)))
customers$divorce <- ifelse(is.na(life_changes), NA_integer_, as.integer(grepl("Divorce", life_changes)))
customers$moved <- ifelse(is.na(life_changes), NA_integer_, as.integer(grepl("Moved place of residence", life_changes)))
customers$had_child <- ifelse(is.na(life_changes), NA_integer_, as.integer(grepl("Had a child", life_changes)))
customers$pregnant <- ifelse(is.na(life_changes), NA_integer_, as.integer(grepl("Became pregnant", life_changes)))

# Group major negative events vs. moving/family changes so cells aren't too sparse
customers$negative_shock <- ifelse(is.na(life_changes), NA_integer_, as.integer(customers$lost_job == 1 | customers$divorce == 1))
customers$logistical_shock <- ifelse(is.na(life_changes), NA_integer_, as.integer(customers$moved == 1 | customers$had_child == 1 | customers$pregnant == 1))

# Substance use: "Yes" -> 1, "Prefer not to say" or true NA -> NA_integer_,
# all other answers (including stopped in recent past) -> 0.
substance_flag <- function(x) {
  out <- ifelse(!is.na(x) & x == "Yes", 1L, 0L)
  out[is.na(x) | (!is.na(x) & x == "Prefer not to say")] <- NA_integer_
  as.integer(out)
}
customers$current_smoker <- substance_flag(customers[["Q-substance-use-cigarettes"]])
customers$current_marijuana <- substance_flag(customers[["Q-substance-use-marijuana"]])
customers$current_alcohol <- substance_flag(customers[["Q-substance-use-alcohol"]])

attr(merged, "year") <- year
attr(customers, "year") <- year
write.csv(merged, paste0("amazon_", year, ".csv"), row.names = FALSE)
write.csv(customers, paste0("customers_", year, ".csv"), row.names = FALSE)

cat("Year:", year, "| Customers:", nrow(customers), "| Orders:", sum(customers$n_orders), "\n")
cat("Survey respondents with no purchases in", year, ":",
    sum(!survey[["Survey ResponseID"]] %in% unique(merged[["Survey ResponseID"]])), "\n")
print(table(customers$underestimator, useNA = "ifany"))

# Underestimators are customers whose actual orders_per_month exceeds their
# reported bracket upper edge; ">10/month" respondents remain NA. Continue to
# 02_features.R to build buying-style features.
