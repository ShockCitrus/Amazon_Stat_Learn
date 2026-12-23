# Report artifacts

- `Do_We_Really_Know_Report_Corrected.tex` — corrected report source (LaTeX).
- `Do_We_Really_Know_Report_Corrected.pdf` — compiled report (5 pages).
- `make_figures.R` — regenerates every report figure from the pipeline outputs.
- `figures/` — generated PNGs (Fig. 1–9).

## Regenerate everything

```bash
# 1. Run the single-file pipeline (2021 + descriptive 2022 check)
Rscript amazon_analysis.R          # writes customers_2021.csv, features_2021.csv, ...

# 2. Rebuild the figures from those outputs
Rscript report/make_figures.R      # writes report/figures/*.png

# 3. Compile the PDF (no pandoc needed)
cd report && pdflatex Do_We_Really_Know_Report_Corrected.tex
          && pdflatex Do_We_Really_Know_Report_Corrected.tex
```

All figures and numbers come from the current six-stage analysis
(`amazon_analysis.R`), not from the earlier draft.
