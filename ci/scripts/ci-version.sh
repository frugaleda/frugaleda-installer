# shellcheck shell=bash
# ci-version.sh — derive the FrugalEDA installer version from config/config.xml
# and (on tag pipelines) validate it against the git tag. SOURCE this file:
#
#   source ci/scripts/ci-version.sh
#
# Exports: BASE_VERSION (e.g. 1.0.0 or 1.0) and VERSION_ONLY (e.g. v1.0.0).
#
# <Version> in config/config.xml is the single source of truth for the
# installer version (independent of the component versions in
# ci/components.yml). Tags accept both vX.Y and vX.Y.Z bases; the base MUST
# equal <Version> literally (v1.0 <-> 1.0, v1.0.0 <-> 1.0.0), or the build
# fails fast.
#
# Copyright (C) 2025-2026 SEFIRA.
# SPDX-License-Identifier: Apache-2.0
# Developed by the FrugalEDA team at SEFIRA

BASE_VERSION=$(sed -nE 's/.*<Version>[[:space:]]*([0-9]+(\.[0-9]+)+)[[:space:]]*<\/Version>.*/\1/p' config/config.xml | head -n1)
if [ -z "$BASE_VERSION" ]; then
    echo "ERROR: <Version> not found in config/config.xml" >&2
    return 1 2>/dev/null || exit 1
fi

if [ -n "${CI_COMMIT_TAG:-}" ]; then
    NORMALIZED_TAG=$(echo "$CI_COMMIT_TAG" | sed -E 's/^v([0-9]+\.[0-9]+(\.[0-9]+)?).*/\1/')
    if [ "$NORMALIZED_TAG" != "$BASE_VERSION" ]; then
        echo "ERROR: git tag '$CI_COMMIT_TAG' (base '$NORMALIZED_TAG') does not match <Version>$BASE_VERSION</Version> in config/config.xml" >&2
        return 1 2>/dev/null || exit 1
    fi
fi

export BASE_VERSION
export VERSION_ONLY="v${BASE_VERSION}"
echo "FrugalEDA installer version: ${VERSION_ONLY}"
