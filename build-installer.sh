#!/usr/bin/env bash
#
# build-installer.sh — build the FrugalEDA installer on this machine.
#
# Runs the SAME scripts as the GitLab CI pipeline:
#   1. ci/scripts/stage-payload.sh   fetch components from the GitLab registries
#                                    (versions: ci/components.yml, overridable by env)
#   2. ci/scripts/build-qtifw.sh     binarycreator -> dist/frugaleda-installer-<v>-<platform>.*
#      (Linux arm64: ci/scripts/build-shell-installer.sh — makeself shell installer)
#
# Usage:
#   ./build-installer.sh [--platform <p>] [--only <c1,c2>] [--exclude <c1,c2>] [--skip-stage] [--clean]
#
#   --platform    target platform (default: this machine). The installer binary
#                 is always built for the HOST; --platform only selects the payload.
#   --only        STAGE only these components, comma-separated (others keep
#                 their currently staged data/); component ids: librepcb,
#                 superlibre, joinusd, l2spice, frugalplot, simulators, examples
#   --exclude     leave these components OUT OF THE INSTALLER after staging,
#                 comma-separated, e.g. joinusd (they are still staged; use
#                 --only if you don't even want them downloaded)
#   --skip-stage  reuse the already staged payload, just rebuild the installer
#   --clean       purge .stage/ downloads before staging
#
# Component versions/sources come from ci/components.yml and can be overridden
# per component with environment variables (see that file for the full list):
#   <NAME>_VERSION=<tag>   fetch that exact registry version instead of the
#                          default pinned in ci/components.yml
#   <NAME>_LOCAL=<path>    skip the registry entirely and use this local
#                          archive/directory/app bundle instead
#
# Examples:
#   ./build-installer.sh
#   ./build-installer.sh --only l2spice,frugalplot     # stage/rebuild just these
#   ./build-installer.sh --exclude joinusd              # build without JOINUS-D
#   L2SPICE_VERSION=v0.9.0 ./build-installer.sh          # pin a registry version
#   JOINUSD_LOCAL=../JOINUS-D-gitlab/deploy/macos/JOINUS-D.app ./build-installer.sh
#                                                         # use a local build instead of the registry
#
# Prerequisites: curl, tar/unzip, binarycreator (Qt Installer Framework) in PATH;
# macOS: hdiutil/ditto (built-in). Linux arm64: makeself.
#
# Copyright (C) 2025-2026 SEFIRA.
# SPDX-License-Identifier: Apache-2.0
# Developed by the FrugalEDA team at SEFIRA

set -euo pipefail
cd "$(dirname "$0")"
# shellcheck source=ci/scripts/lib.sh
source ci/scripts/lib.sh

PLATFORM="${PLATFORM:-}"
STAGE_ARGS=(); BUILD_ARGS=(); SKIP_STAGE=0
while [ $# -gt 0 ]; do
    case "$1" in
        --platform)   PLATFORM="$2"; shift 2 ;;
        --only)       STAGE_ARGS+=(--only "$2"); shift 2 ;;
        --exclude)    BUILD_ARGS+=(--exclude "$2"); shift 2 ;;
        --clean)      STAGE_ARGS+=(--clean); shift ;;
        --skip-stage) SKIP_STAGE=1; shift ;;
        -h|--help)    sed -n '2,42p' "$0"; exit 0 ;;
        *) die "unknown argument: $1 (see --help)" ;;
    esac
done
[ -n "$PLATFORM" ] || PLATFORM=$(detect_platform)
export PLATFORM

[ "$SKIP_STAGE" = 1 ] || ci/scripts/stage-payload.sh --platform "$PLATFORM" ${STAGE_ARGS[@]+"${STAGE_ARGS[@]}"}

case "$PLATFORM" in
    ubuntu2404-arm64|centos9-arm64)
        ci/scripts/build-shell-installer.sh --platform "$PLATFORM" ${BUILD_ARGS[@]+"${BUILD_ARGS[@]}"} ;;
    *)
        ci/scripts/build-qtifw.sh --platform "$PLATFORM" ${BUILD_ARGS[@]+"${BUILD_ARGS[@]}"} ;;
esac
