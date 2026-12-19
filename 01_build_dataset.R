# ==============================================================================
# Root main question: Is underestimating Amazon order frequency mainly caused by
# account sharing, or do solo shoppers also lose track when they buy low-priced
# everyday items—and does it lead to higher spend per order? (underestimating is
# defined inside the pdf)
#
# Question 1: How do we measure true vs. self-reported order frequency
# cleanly for a single post-COVID year (2021)?
# For that we will group item rows by distinct (customer, Order Date) and comparing
# actual monthly orders against each survey bracket will isolate well-defined
# underestimators without mixing multi-year habits.
# ==============================================================================

library(ggplot2)

# --- Settings (change year to 2022 for Stage 06 robustness check) -------------
year <- 2021
purchases_path <- "amazon-purchases.csv"
survey_path <- "survey.csv"
output_path <- paste0("amazon_", year, ".csv")
customers_path <- paste0("customers_", year, ".csv")

# --- Process 1: How do we isolate one clean year of purchases? ----------------
# check.names = FALSE keeps original column names; colClasses = "character" prevents quote/comma issues
purchases <- read.csv(
  purchases_path,
  check.names = FALSE,
  colClasses = "character",
  na.strings = character(0),
  comment.char = "",
  encoding = "UTF-8"
)

survey <- read.csv(
  survey_path,
  check.names = FALSE,
  colClasses = "character",
  na.strings = character(0),
  comment.char = "",
  encoding = "UTF-8"
)

survey <- survey[!duplicated(survey[["Survey ResponseID"]]), ]
purchases <- purchases[substr(purchases[["Order Date"]], 1, 4) == as.character(year), ]

merged <- merge(purchases, survey, by = "Survey ResponseID", all.x = TRUE, sort = FALSE)

# --- Process 2: How many distinct orders does each customer actually place? ---
id <- merged[["Survey ResponseID"]]
order_date <- merged[["Order Date"]]
category <- merged[["Category"]]

n_items_tab <- table(id)

# Combine ID and date/category into one string to count unique orders and categories
uniq_date <- !duplicated(paste(id, order_date, sep = "|"))
n_orders_tab <- table(id[uniq_date])

has_cat <- category != ""
uniq_cat <- !duplicated(paste(id[has_cat], category[has_cat], sep = "|"))
n_cats_tab <- table(id[has_cat][uniq_cat])

items_summary <- data.frame(
  "Survey ResponseID" = names(n_items_tab),
  n_items = as.integer(n_items_tab),
  n_categories = as.integer(n_cats_tab[names(n_items_tab)]),
  n_orders = as.integer(n_orders_tab[names(n_items_tab)]),
  check.names = FALSE,
  stringsAsFactors = FALSE
)
items_summary$n_categories[is.na(items_summary$n_categories)] <- 0L

customers <- merge(items_summary, survey, by = "Survey ResponseID", all.x = TRUE, sort = FALSE)
customers$orders_per_month <- customers$n_orders / 12

# --- Process 3: Who qualifies as an underestimator vs. excluded (>10)? --------
# "More than 10 times per month" has no upper bound, so underestimator = NA there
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

# Intermediate visual check: see actual monthly orders vs. self-reported cutoffs (5 and 10)
plot_df <- customers
plot_df$reported_often <- factor(
  plot_df$reported_often,
  levels = c("Less than 5 times per month", "5 - 10 times per month", "More than 10 times per month")
)

p_freq <- ggplot(plot_df, aes(x = orders_per_month)) +
  geom_histogram(binwidth = 0.5, fill = "#4C78A8", color = "white") +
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
customers$solo_account <- as.integer(customers[["Q-amazon-use-howmany"]] == "1 (just me!)")
customers$solo_household <- as.integer(customers[["Q-amazon-use-hh-size"]] == "1 (just me!)")

life_changes <- customers[["Q-life-changes"]]
customers$lost_job <- as.integer(grepl("Lost a job", life_changes))
customers$divorce <- as.integer(grepl("Divorce", life_changes))
customers$moved <- as.integer(grepl("Moved place of residence", life_changes))
customers$had_child <- as.integer(grepl("Had a child", life_changes))
customers$pregnant <- as.integer(grepl("Became pregnant", life_changes))

customers$negative_shock <- as.integer(customers$lost_job == 1 | customers$divorce == 1)
customers$logistical_shock <- as.integer(customers$moved == 1 | customers$had_child == 1 | customers$pregnant == 1)

customers$current_smoker <- as.integer(customers[["Q-substance-use-cigarettes"]] == "Yes")
customers$current_marijuana <- as.integer(customers[["Q-substance-use-marijuana"]] == "Yes")
customers$current_alcohol <- as.integer(customers[["Q-substance-use-alcohol"]] == "Yes")

write.csv(merged, output_path, row.names = FALSE)
write.csv(customers, customers_path, row.names = FALSE)

cat("Year:", year, "| Customers:", nrow(customers), "| Orders:", sum(customers$n_orders), "\n")
print(table(customers$underestimator, useNA = "ifany"))

#  In 2021, 393 of 4,490 defined customers (8.75%) exceed their reported
# bracket (372 in ">10/month" excluded as NA), and the plot shows clear right
# tails crossing the 5- and 10-order cutoffs—ready for per-order features next.
