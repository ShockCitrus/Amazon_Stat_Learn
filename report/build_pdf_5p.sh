#!/usr/bin/env bash
# Build the condensed (max 5 pages) PDF report from report/final_report_5p.md.
# Requires pandoc and a working XeLaTeX installation.
# Optional local check: if pdfinfo exists, print the page count (target: at
# most 5 pages). This is a note only and never fails the build.
set -euo pipefail

cd "$(dirname "$0")"

PANDOC="${PANDOC:-pandoc}"

"$PANDOC" final_report_5p.md \
  -o report_5p.pdf \
  --pdf-engine=xelatex \
  --listings \
  -H report_header.tex \
  -V geometry:margin=1.7cm \
  -V fontsize=10pt \
  -V linestretch=0.98 \
  -V linkcolor=blue \
  -V urlcolor=blue

echo "wrote $(pwd)/report_5p.pdf"

# Page-count note: only when pdfinfo is installed; silent otherwise.
if command -v pdfinfo >/dev/null 2>&1; then
  pages=$(pdfinfo report_5p.pdf | awk '/^Pages:/ {print $2}')
  echo "pages: ${pages:-unknown} (target: at most 5)"
fi
