#!/usr/bin/env bash
#
# build-readme-html.sh — build readme/README.html from readme/README.md, and
# readme/assets/frugaleda-design-flow.png from its SVG.
#
# readme/ holds the "Getting started" guide installed at the top of the
# FrugalEDA folder by the core component (staged by stage-payload.sh):
#   README.md       source, also shipped (readable as plain text)
#   README.html     self-contained page (CSS and diagram embedded), shipped
#   assets/         diagram: SVG source + PNG for README.md (PNG shipped)
#   readme.css      style of README.html
#
# README.html and the PNG are COMMITTED (the CI runners have no pandoc):
# run this script after every change to README.md, readme.css or the SVG.
# README.html embeds the SVG (sharp at any zoom); README.md shows the PNG.
#
# Requires pandoc (>= 3) and rsvg-convert (librsvg).
#
# Usage (from the repository root):
#   ci/scripts/build-readme-html.sh
#
# Copyright (C) 2025-2026 SEFIRA.
# SPDX-License-Identifier: Apache-2.0
# Developed by the FrugalEDA team at SEFIRA

set -euo pipefail

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
cd "$ROOT"
# shellcheck source=lib.sh
source ci/scripts/lib.sh

README_DIR="$ROOT/readme"
DIAGRAM="frugaleda-design-flow"

command -v pandoc >/dev/null       || die "pandoc not found (macOS: brew install pandoc)"
command -v rsvg-convert >/dev/null || die "rsvg-convert not found (macOS: brew install librsvg)"

log "Diagram -> readme/assets/${DIAGRAM}.png"
rsvg-convert -w 1360 "$README_DIR/assets/${DIAGRAM}.svg" -o "$README_DIR/assets/${DIAGRAM}.png"

log "README.md -> readme/README.html"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/readme.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
# The HTML page embeds the SVG instead of the PNG.
sed "s:assets/${DIAGRAM}\.png:assets/${DIAGRAM}.svg:g" "$README_DIR/README.md" > "$tmp/README.md"
pandoc "$tmp/README.md" \
    --from gfm --to html5 --standalone --embed-resources \
    --resource-path "$README_DIR" \
    --css "$README_DIR/readme.css" \
    --metadata title="Getting started with FrugalEDA" \
    --output "$README_DIR/README.html"

info "-> readme/README.html ($(du -k "$README_DIR/README.html" | cut -f1) KB)"
