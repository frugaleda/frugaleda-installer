#!/usr/bin/env bash
#
# render-meta.sh — generate packages/*/meta/package.xml from package.xml.in,
# and the shell installer scripts from shell-installer/*.in (Linux arm64).
#
# package.xml is NOT committed: component versions must always reflect what
# stage-payload.sh actually fetched (ci/components.yml + overrides), so the
# QtIFW metadata is rendered at build time from the templates.
#
# Placeholders replaced in every *.in file under packages/*/meta/ and
# shell-installer/ (both installers get the same values):
#   @INSTALLER_VERSION@      1.0.0            (from config/config.xml)
#   @RELEASE_DATE@           2026-09-18       (today, UTC)
#   @PLATFORM@               macos-arm64
#   @LIBREPCB_VERSION@       2.1.1            @LIBREPCB_DATA_VERSION@  2
#   @SUPERLIBRE_VERSION@     v0.3             @SUPERLIBRE_VERSION_NUM@ 0.3
#   @JOINUSD_VERSION@ / _NUM, @L2SPICE_VERSION@ / _NUM, @FRUGALPLOT_VERSION@ / _NUM
#   @JSIM_VERSION@ / _NUM,   @JOSIM_VERSION@ / _NUM
#   @SUPERLIBRE_FOLDER@      Superconductors.lplib
#
# Also generates packages/core/meta/license-frugaleda-apache2.txt (licence of
# the installer itself) from NOTICE.txt, config/LOGO-LICENSE.txt, LICENSE.txt.
#
# <Version> in package.xml needs the numeric form (QtIFW rejects a leading "v"),
# descriptions may use the raw tag form.
#
# Usually called by stage-payload.sh; can be run alone after sourcing
# ci/scripts/load-components.sh and ci/scripts/ci-version.sh.
#
# Copyright (C) 2025-2026 SEFIRA.
# SPDX-License-Identifier: Apache-2.0
# Developed by the FrugalEDA team at SEFIRA

set -euo pipefail

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
cd "$ROOT"
[ -n "${BASE_VERSION:-}" ] || source ci/scripts/ci-version.sh
[ -n "${LIBREPCB_VERSION:-}" ] || source ci/scripts/load-components.sh

num() { echo "${1#v}"; }
RELEASE_DATE=$(date -u +%Y-%m-%d)
PLATFORM="${PLATFORM:-unknown}"
SUPERLIBRE_FOLDER="${SUPERLIBRE_FOLDER:-Superconductors.lplib}"

SED_ARGS=(
    -e "s|@INSTALLER_VERSION@|${BASE_VERSION}|g"
    -e "s|@RELEASE_DATE@|${RELEASE_DATE}|g"
    -e "s|@PLATFORM@|${PLATFORM}|g"
    -e "s|@LIBREPCB_VERSION@|${LIBREPCB_VERSION}|g"
    -e "s|@LIBREPCB_DATA_VERSION@|${LIBREPCB_DATA_VERSION}|g"
    -e "s|@SUPERLIBRE_FOLDER@|${SUPERLIBRE_FOLDER}|g"
)
for pfx in SUPERLIBRE JOINUSD L2SPICE FRUGALPLOT JSIM JOSIM; do
    raw=$(eval "echo \"\${${pfx}_VERSION:-}\"")
    SED_ARGS+=(-e "s|@${pfx}_VERSION_NUM@|$(num "$raw")|g" -e "s|@${pfx}_VERSION@|${raw}|g")
done

count=0
for tpl in packages/*/meta/*.in shell-installer/*.in; do
    [ -f "$tpl" ] || continue
    out="${tpl%.in}"
    sed "${SED_ARGS[@]}" "$tpl" > "$out"
    if grep -q '@[A-Z_]*@' "$out"; then
        echo "ERROR: unresolved placeholder in $out:" >&2
        grep -n '@[A-Z_]*@' "$out" >&2
        exit 1
    fi
    count=$((count + 1))
done
echo "   rendered $count metadata file(s) (release date ${RELEASE_DATE})"

# Licence of the core component (the installer itself), shown and accepted
# in both installers: NOTICE.txt + config/LOGO-LICENSE.txt + LICENSE.txt,
# so that the repository files stay the single source.
core_lic=packages/core/meta/license-frugaleda-apache2.txt
for f in NOTICE.txt config/LOGO-LICENSE.txt LICENSE.txt; do
    [ -f "$f" ] || { echo "ERROR: $f is missing" >&2; exit 1; }
done
{
    cat NOTICE.txt
    printf '\n\n'; cat config/LOGO-LICENSE.txt
    printf '\n\n'; cat LICENSE.txt
} > "$core_lic"
echo "   generated $core_lic"
