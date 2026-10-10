#!/usr/bin/env bash
#
# mirror-librepcb.sh — mirror the official LibrePCB release binaries into this
# project's generic package registry ("librepcb-mirror/<v>/"), so that every
# FrugalEDA component comes from GitLab (design rule #2), with a pinned,
# checksummed copy of a project that is not itself on GitLab.
#
# Downloads, from https://download.librepcb.org/releases/<v>/ :
#   librepcb-<v>-mac-arm64.dmg
#   librepcb-<v>-mac-x86_64.dmg
#   librepcb-<v>-windows-x86_64.zip
#   librepcb-<v>-linux-x86_64.tar.gz
#   sha256sums.txt
# verifies each file against sha256sums.txt, then uploads the same filenames
# (unchanged) + sha256sums.txt to librepcb-mirror/<v>/. A file already present
# in the registry is neither re-downloaded nor re-uploaded.
#
# linux-aarch64 is NOT produced here: it is built from source by the separate
# build:librepcb:linux-arm64 job (ci/scripts/build-librepcb-arm64.sh) and
# uploaded to the same registry path as librepcb-<v>-linux-aarch64.tar.gz,
# with its OWN checksum file sha256sums-linux-aarch64.txt (upstream's
# sha256sums.txt is mirrored byte-identical and has no aarch64 line).
#
# Usage (from the repository root, normally run by ci/mirror-librepcb.yml):
#   ci/scripts/mirror-librepcb.sh
#
# Inputs: ci/components.yml (LIBREPCB_VERSION, LIBREPCB_UPSTREAM_URL,
# LIBREPCB_MIRROR_PACKAGE). Relies on the CI job environment for the upload
# (see ci-upload.sh): CI_API_V4_URL, CI_PROJECT_ID, CI_JOB_TOKEN.
#
# Copyright (C) 2025-2026 SEFIRA.
# SPDX-License-Identifier: Apache-2.0
# Developed by the FrugalEDA team at SEFIRA

set -euo pipefail

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
cd "$ROOT"
# shellcheck source=lib.sh
source ci/scripts/lib.sh
# shellcheck source=load-components.sh
source ci/scripts/load-components.sh

VER="${LIBREPCB_VERSION:?LIBREPCB_VERSION must be pinned in ci/components.yml}"
BASE_URL="${LIBREPCB_UPSTREAM_URL}/${VER}"
REG="${LIBREPCB_MIRROR_PACKAGE}"

DL="$ROOT/.stage/mirror-librepcb"
rm -rf "$DL"
mkdir -p "$DL"

log "Mirroring LibrePCB ${VER} into ${REG}/${VER}/"

# already_uploaded <remote-filename> — in THIS project's registry (where ci-upload.sh writes)
already_uploaded() { gl_file_exists "$CI_PROJECT_ID" "$REG" "$VER" "$1"; }

# Official sha256sums.txt always needed locally to verify each asset, even
# when every asset is already mirrored (kept for a fresh checksum re-check).
info "download: sha256sums.txt"
curl -fsSL -o "$DL/sha256sums.txt" "${BASE_URL}/sha256sums.txt" || die "cannot download sha256sums.txt from ${BASE_URL}"

ASSETS="librepcb-${VER}-mac-arm64.dmg librepcb-${VER}-mac-x86_64.dmg librepcb-${VER}-windows-x86_64.zip librepcb-${VER}-linux-x86_64.tar.gz"

for asset in $ASSETS; do
    if already_uploaded "$asset"; then
        info "already mirrored: $asset"
        continue
    fi
    info "download: $asset"
    curl -fSL --progress-bar -o "$DL/$asset" "${BASE_URL}/${asset}" || die "download failed: ${BASE_URL}/${asset}"
    verify_sha256 "$DL/$asset" "$DL/sha256sums.txt"
    ci/scripts/ci-upload.sh "$REG" "$VER" "$asset" "$DL/$asset"
done

if already_uploaded "sha256sums.txt"; then
    info "already mirrored: sha256sums.txt"
else
    ci/scripts/ci-upload.sh "$REG" "$VER" "sha256sums.txt" "$DL/sha256sums.txt"
fi

log "LibrePCB ${VER} mirror up to date (linux-aarch64 excluded, see build:librepcb:linux-arm64)"
