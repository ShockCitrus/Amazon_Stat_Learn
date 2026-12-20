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

# Default to 2021 (cleanest post-COVID year); we'll switch this to 2022 at the end
# when we check if habits stayed similar across years
if (!exists("year") || !is.numeric(year) || length(year) != 1 || is.na(year)) year <- 2021

# --- Process 1: How do we isolate one clean year of purchases? ----------------
# Read the raw files once and keep them in memory so switching years later is fast.
# check.names = FALSE keeps hyphens/spaces in survey headers; character prevents quote bugs.
if (!exists("purchases_raw") || !is.data.frame(purchases_raw)) {
  purchases_raw <- read.csv(
    "amazon-purchases.csv",
    check.names = FALSE,
    colClasses = "character",
    na.strings = character(0),
    comment.char = "",
    encoding = "UTF-8"
  )
}

if (!exists("survey") || !is.data.frame(survey)) {
  survey <- read.csv(
    "survey.csv",
    check.names = FALSE,
    colClasses = "character",
    na.strings = character(0),
    comment.char = "",
    encoding = "UTF-8"
  )
  survey <- survey[!duplicated(survey[["Survey ResponseID"]]), ]
}

purchases <- purchases_raw[substr(purchases_raw[["Order Date"]], 1, 4) == as.character(year), ]
merged <- merge(purchases, survey, by = "Survey ResponseID", all.x = TRUE, sort = FALSE)

# --- Process 2: How many distinct orders does each customer actually place? ---
id <- merged[["Survey ResponseID"]]
order_date <- merged[["Order Date"]]
category <- merged[["Category"]]

n_items_tab <- table(id)

# Glue ID and date together so each day counts as 1 order even if multiple items were bought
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
# "More than 10 times per month" has no upper limit, so we leave it as NA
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
customers$solo_account <- as.integer(customers[["Q-amazon-use-howmany"]] == "1 (just me!)")
customers$solo_household <- as.integer(customers[["Q-amazon-use-hh-size"]] == "1 (just me!)")

life_changes <- customers[["Q-life-changes"]]
customers$lost_job <- ifelse(is.na(life_changes), NA_integer_, as.integer(grepl("Lost a job", life_changes)))
customers$divorce <- ifelse(is.na(life_changes), NA_integer_, as.integer(grepl("Divorce", life_changes)))
customers$moved <- ifelse(is.na(life_changes), NA_integer_, as.integer(grepl("Moved place of residence", life_changes)))
customers$had_child <- ifelse(is.na(life_changes), NA_integer_, as.integer(grepl("Had a child", life_changes)))
customers$pregnant <- ifelse(is.na(life_changes), NA_integer_, as.integer(grepl("Became pregnant", life_changes)))

# Group major negative events vs. moving/family changes so cells aren't too sparse
customers$negative_shock <- ifelse(is.na(life_changes), NA_integer_, as.integer(customers$lost_job == 1 | customers$divorce == 1))
customers$logistical_shock <- ifelse(is.na(life_changes), NA_integer_, as.integer(customers$moved == 1 | customers$had_child == 1 | customers$pregnant == 1))

customers$current_smoker <- as.integer(customers[["Q-substance-use-cigarettes"]] == "Yes")
customers$current_marijuana <- as.integer(customers[["Q-substance-use-marijuana"]] == "Yes")
customers$current_alcohol <- as.integer(customers[["Q-substance-use-alcohol"]] == "Yes")

write.csv(merged, paste0("amazon_", year, ".csv"), row.names = FALSE)
write.csv(customers, paste0("customers_", year, ".csv"), row.names = FALSE)

attr(merged, "year") <- year
attr(customers, "year") <- year

cat("Year:", year, "| Customers:", nrow(customers), "| Orders:", sum(customers$n_orders), "\n")
print(table(customers$underestimator, useNA = "ifany"))

#  In 2021, 393 of 4,490 defined customers (8.75%) cross their reported
# bracket (with 372 in ">10/month" kept as NA). Now we move on to buying-style features.
