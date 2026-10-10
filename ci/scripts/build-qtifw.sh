#!/usr/bin/env bash
#
# build-qtifw.sh — build the FrugalEDA offline installer with the Qt Installer
# Framework (binarycreator) from the staged payload, and package it under
# dist/ with a checksum file:
#
#   macOS    dist/frugaleda-installer-<v>-<platform>.zip   (zipped FrugalEDA-Installer.app)
#   Linux    dist/frugaleda-installer-<v>-<platform>.run
#   Windows  dist/frugaleda-installer-<v>-<platform>.exe   (run from Git-Bash; see build-qtifw.ps1)
#   +        dist/checksums-<platform>.txt
#
# Prerequisites: `binarycreator` in PATH (QtIFW >= 4.x), payload staged by
# ci/scripts/stage-payload.sh for the SAME platform (packages/*/data +
# rendered package.xml).
#
# Usage (from the repository root):
#   ci/scripts/build-qtifw.sh [--platform <p>] [--exclude <c1,c2>]
#
#   --exclude   comma-separated component ids to leave out of this installer
#               (e.g. joinusd while it has no release). Component ids are the
#               folder names under packages/ (QtIFW: folder name = component name).
#
# Copyright (C) 2025-2026 SEFIRA.
# SPDX-License-Identifier: Apache-2.0
# Developed by the FrugalEDA team at SEFIRA

set -euo pipefail

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
cd "$ROOT"
# shellcheck source=lib.sh
source ci/scripts/lib.sh
# shellcheck source=ci-version.sh
source ci/scripts/ci-version.sh

PLATFORM="${PLATFORM:-}"
EXCLUDE=""
while [ $# -gt 0 ]; do
    case "$1" in
        --platform) PLATFORM="$2"; shift 2 ;;
        --exclude)  EXCLUDE="$2"; shift 2 ;;
        -h|--help)  sed -n '2,25p' "$0"; exit 0 ;;
        *) die "unknown argument: $1" ;;
    esac
done
[ -n "$PLATFORM" ] || PLATFORM=$(detect_platform)
FAMILY=$(os_family "$PLATFORM")

command -v binarycreator >/dev/null 2>&1 || die "binarycreator not found in PATH (install the Qt Installer Framework and add its bin/ folder to PATH)"

# Every component present in packages/ must have been staged (data/ + package.xml).
for meta in packages/*/meta; do
    comp=$(basename "$(dirname "$meta")")
    [ -f "$meta/package.xml" ] || die "packages/$comp/meta/package.xml missing — run ci/scripts/stage-payload.sh first"
done

NAME="frugaleda-installer-${VERSION_ONLY}-${PLATFORM}"
BUILD="$ROOT/build"; DIST="$ROOT/dist"
rm -rf "$BUILD"; mkdir -p "$BUILD" "$DIST"

EXCLUDE_ARGS=()
if [ -n "$EXCLUDE" ]; then
    EXCLUDE_ARGS=(--exclude "$EXCLUDE")
    info "excluding components: $EXCLUDE"
fi

case "$FAMILY" in
    macos)   OUT="$BUILD/FrugalEDA-Installer.app" ;;
    linux)   OUT="$BUILD/${NAME}.run" ;;
    windows) OUT="$BUILD/${NAME}.exe" ;;
esac

log "binarycreator -> $(basename "$OUT")"
binarycreator --offline-only \
    --config config/config.xml \
    --packages packages \
    ${EXCLUDE_ARGS[@]+"${EXCLUDE_ARGS[@]}"} \
    --verbose \
    "$OUT"

log "Packaging -> dist/"
case "$FAMILY" in
    macos)
        [ -d "$OUT" ] || die "$OUT was not produced"
        rm -f "$DIST/${NAME}.zip"
        /usr/bin/ditto -c -k --keepParent "$OUT" "$DIST/${NAME}.zip"
        FINAL="$DIST/${NAME}.zip" ;;
    linux)
        chmod +x "$OUT"; mv -f "$OUT" "$DIST/"; FINAL="$DIST/${NAME}.run" ;;
    windows)
        mv -f "$OUT" "$DIST/"; FINAL="$DIST/${NAME}.exe" ;;
esac
( cd "$DIST" && { sha256sum "$(basename "$FINAL")" 2>/dev/null || shasum -a 256 "$(basename "$FINAL")"; } > "checksums-${PLATFORM}.txt" )
[ -f "artifacts/bom-${PLATFORM}.txt" ] && cp "artifacts/bom-${PLATFORM}.txt" "$DIST/"

log "Installer ready"
ls -lh "$FINAL" "$DIST/checksums-${PLATFORM}.txt"
