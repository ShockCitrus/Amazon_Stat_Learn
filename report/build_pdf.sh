#!/usr/bin/env bash
# Build the final PDF report from report/final_report.md.
# Requires pandoc and a working XeLaTeX installation.
set -euo pipefail

cd "$(dirname "$0")"

PANDOC="${PANDOC:-pandoc}"

"$PANDOC" final_report.md \
  -o report.pdf \
  --pdf-engine=xelatex \
  --toc \
  --toc-depth=2 \
  --listings \
  -H report_header.tex \
  -V geometry:margin=2cm \
  -V fontsize=10pt \
  -V linkcolor=blue \
  -V urlcolor=blue

echo "wrote $(pwd)/report.pdf"
