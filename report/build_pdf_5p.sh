#!/usr/bin/env bash
# Build the condensed (max 5 pages) PDF report from report/final_report_5p.md.
# Requires pandoc and a working XeLaTeX installation.
set -euo pipefail

cd "$(dirname "$0")"

PANDOC="${PANDOC:-pandoc}"

"$PANDOC" final_report_5p.md \
  -o report_5p.pdf \
  --pdf-engine=xelatex \
  --listings \
  -H report_header.tex \
  -V geometry:margin=1.9cm \
  -V fontsize=10pt \
  -V linestretch=1.0 \
  -V linkcolor=blue \
  -V urlcolor=blue

echo "wrote $(pwd)/report_5p.pdf"
