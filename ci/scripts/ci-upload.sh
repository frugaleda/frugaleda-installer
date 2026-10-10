#!/usr/bin/env bash
#
# ci-upload.sh — upload one file to the GitLab generic package registry.
#
# Usage: ci-upload.sh <registry-name> <version> <remote-filename> <local-path>
# Example:
#   ci/scripts/ci-upload.sh "$LIBREPCB_MIRROR_PACKAGE" "$LIBREPCB_VERSION" \
#       "librepcb-${LIBREPCB_VERSION}-mac-arm64.dmg" \
#       ".stage/downloads/librepcb/librepcb-${LIBREPCB_VERSION}-mac-arm64.dmg"
#
# Relies on the CI job environment: CI_API_V4_URL, CI_PROJECT_ID, CI_JOB_TOKEN.
#
# Copyright (C) 2025-2026 SEFIRA.
# SPDX-License-Identifier: Apache-2.0
# Developed by the FrugalEDA team at SEFIRA

set -euo pipefail

REG="${1:?registry name}"
VER="${2:?version}"
REMOTE="${3:?remote filename}"
LOCAL="${4:?local path}"

URL="${CI_API_V4_URL}/projects/${CI_PROJECT_ID}/packages/generic/${REG}/${VER}/${REMOTE}"
echo "Uploading ${LOCAL} -> ${URL}"
curl --fail --silent --show-error \
     --header "JOB-TOKEN: ${CI_JOB_TOKEN}" \
     --upload-file "${LOCAL}" \
     "${URL}"
echo
echo "  uploaded: ${REMOTE}"
