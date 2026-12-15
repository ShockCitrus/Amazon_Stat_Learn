# Amazon Statistical Learning

Statistical learning project analysing buying tendencies in an Amazon purchase
survey.

## Data

Two source files (kept out of git because they are large or regenerable):

| File | Size | Description |
|---|---|---|
| `survey.csv` | ~1.3 MB | One row per customer: demographics, Amazon usage, attitudes |
| `amazon-purchases.csv` | ~299 MB | One row per purchased item, linked by `Survey ResponseID` |
| `amazon_merged.csv` | ~737 MB | Generated output (see below) |

The join key is `Survey ResponseID` (customer id). The survey has one row per
customer (5,027); purchases have one row per item (1,850,717), so the merge is a
**left join that keeps every purchase row** and attaches the customer's survey
answers.

## Reproducing the merged dataset

```r
Rscript merge_datasets.R   # writes amazon_merged.csv
```

`merge_datasets.R` reads both CSVs, left-joins the survey answers onto the
purchases, and writes the combined file.

Note: `data.table::fread` in the tested environment (1.18.6.1) does not unescape
doubled quotes inside quoted fields and strips trailing whitespace, which
corrupts product titles. Use base `read.csv()` or `readr::read_csv()` to load
these files.

## Repository layout

- `merge_datasets.R` — merges purchases with survey answers
- `README.md`

Large CSVs are listed in `.gitignore`; they should be regenerated locally.
