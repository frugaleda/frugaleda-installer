#!/usr/bin/env bash
#
# build-shell-installer.sh — build the FrugalEDA shell installer (Linux arm64,
# where Qt ships no Installer Framework) from the staged payload: a
# self-extracting makeself archive, packaged under dist/ like the QtIFW ones:
#
#   dist/frugaleda-installer-<v>-<platform>.run
#   dist/checksums-<platform>.txt     dist/bom-<platform>.txt
#
# The archive holds shell-installer/{install.sh,lib.sh,uninstall.sh} (rendered
# by render-meta.sh), the component list and licences taken from the QtIFW
# metadata (packages/*/meta/package.xml + license files — one source for both
# installers), and packages/*/data. install.sh does the rest (design §8).
#
# Pure shell packaging: runs on Linux or macOS (payload staged for a Linux
# platform, e.g. ./build-installer.sh --platform ubuntu2404-arm64).
#
# Prerequisites: payload staged by ci/scripts/stage-payload.sh for the SAME
# platform; curl, tar, gzip. makeself is fetched at the version pinned in
# ci/components.yml (MAKESELF_VERSION / MAKESELF_SHA256).
#
# Usage (from the repository root):
#   ci/scripts/build-shell-installer.sh [--platform <p>] [--exclude <c1,c2>]
#
#   --exclude   comma-separated component ids to leave out (as build-qtifw.sh)
#
# Copyright (C) 2025-2026 SEFIRA.
# SPDX-License-Identifier: Apache-2.0
# Developed by the FrugalEDA team at SEFIRA

set -euo pipefail
# pipefail + set -e: never pipe into a reader that stops early (head, grep -q,
# awk ...exit) — see build-librepcb-arm64.sh. Use 'sed -n 1p' or files.

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
cd "$ROOT"
# shellcheck source=lib.sh
source ci/scripts/lib.sh
# shellcheck source=load-components.sh
source ci/scripts/load-components.sh
# shellcheck source=ci-version.sh
source ci/scripts/ci-version.sh

PLATFORM="${PLATFORM:-}"
EXCLUDE=""
while [ $# -gt 0 ]; do
    case "$1" in
        --platform) PLATFORM="$2"; shift 2 ;;
        --exclude)  EXCLUDE="$2"; shift 2 ;;
        -h|--help)  sed -n '2,27p' "$0"; exit 0 ;;
        *) die "unknown argument: $1" ;;
    esac
done
[ -n "$PLATFORM" ] || PLATFORM=$(detect_platform)
[ "$(os_family "$PLATFORM")" = linux ] || die "the shell installer is for Linux platforms (got $PLATFORM)"

for f in install.sh uninstall.sh lib.sh; do
    [ -f "shell-installer/$f" ] || die "shell-installer/$f missing — run ci/scripts/stage-payload.sh first (it renders install.sh/uninstall.sh)"
done
excluded() { case ",$EXCLUDE," in *",$1,"*) return 0 ;; esac; return 1; }

NAME="frugaleda-installer-${VERSION_ONLY}-${PLATFORM}"
BUILD="$ROOT/build/shell-installer"; PAYLOAD="$BUILD/payload"; DIST="$ROOT/dist"
rm -rf "$BUILD"; mkdir -p "$PAYLOAD/data" "$PAYLOAD/licenses" "$DIST"

# ---------------------------------------------------------------------------
# makeself, pinned
# ---------------------------------------------------------------------------
MS_VER="${MAKESELF_VERSION:?MAKESELF_VERSION must be pinned in ci/components.yml}"
MS_DIR="$ROOT/.stage/tools/makeself-${MS_VER}"
if [ ! -x "$MS_DIR/makeself.sh" ]; then
    log "Fetching makeself ${MS_VER}"
    mkdir -p "$ROOT/.stage/tools"
    MS_RUN="$ROOT/.stage/tools/makeself-${MS_VER}.run"
    curl -fsSL -o "$MS_RUN" "https://github.com/megastep/makeself/releases/download/release-${MS_VER}/makeself-${MS_VER}.run" \
        || die "makeself ${MS_VER} download failed"
    echo "${MAKESELF_SHA256:?MAKESELF_SHA256 must be pinned in ci/components.yml}  $MS_RUN" > "$MS_RUN.sha256"
    if command -v sha256sum >/dev/null 2>&1; then sha256sum -c "$MS_RUN.sha256" >/dev/null; else shasum -a 256 -c "$MS_RUN.sha256" >/dev/null; fi \
        || die "makeself ${MS_VER} checksum mismatch"
    rm -rf "$MS_DIR"
    sh "$MS_RUN" --quiet --noexec --target "$MS_DIR" >/dev/null || die "cannot unpack makeself"
    rm -f "$MS_RUN" "$MS_RUN.sha256"
fi

# ---------------------------------------------------------------------------
# Component list + licences, from the QtIFW metadata
# components.tsv: id <TAB> display name <TAB> default <TAB> forced <TAB> deps
#                 (sorted by SortingPriority, highest first = QtIFW order)
# licenses.tsv:   id <TAB> licence name <TAB> licenses/<id>/<file>
# ---------------------------------------------------------------------------
log "Collecting components${EXCLUDE:+ (excluding: $EXCLUDE)}"
xml() { sed -n "s:.*<$2>[[:space:]]*\(.*[^[:space:]]\)[[:space:]]*</$2>.*:\1:p" "$1" | sed -n 1p; }
TAB=$(printf '\t')
: > "$BUILD/components.unsorted"; : > "$PAYLOAD/licenses.tsv"
INCLUDED=""
for meta in packages/*/meta; do
    id=$(basename "$(dirname "$meta")")
    excluded "$id" && continue
    pkg="$meta/package.xml"
    [ -f "$pkg" ] || die "packages/$id/meta/package.xml missing — run ci/scripts/stage-payload.sh first"
    INCLUDED="$INCLUDED $id"
    name=$(xml "$pkg" DisplayName); def=$(xml "$pkg" Default); forced=$(xml "$pkg" ForcedInstallation)
    deps=$(xml "$pkg" Dependencies | tr -d ' '); prio=$(xml "$pkg" SortingPriority)
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "${prio:-0}" "$id" "$name" "${def:-false}" "${forced:-false}" "$deps" >> "$BUILD/components.unsorted"
    # <License name="..." file="..."/>
    sed -n "s:.*<License[[:space:]]*name=\"\([^\"]*\)\"[[:space:]]*file=\"\([^\"]*\)\".*:\1${TAB}\2:p" "$pkg" > "$BUILD/lic.$id"
    while IFS="$TAB" read -r lname lfile; do
        [ -n "$lfile" ] || continue
        [ -f "$meta/$lfile" ] || die "packages/$id/meta/$lfile (licence of $id) not found"
        mkdir -p "$PAYLOAD/licenses/$id"
        cp "$meta/$lfile" "$PAYLOAD/licenses/$id/"
        printf '%s\t%s\t%s\n' "$id" "$lname" "licenses/$id/$lfile" >> "$PAYLOAD/licenses.tsv"
    done < "$BUILD/lic.$id"
    # payload: packages/<id>/data/<top folder> -> data/<id>/<top folder>
    if [ "$(sed -n 's:.*<ForcedInstallation>\(.*\)</ForcedInstallation>.*:\1:p' "$pkg")" != true ]; then
        [ -d "packages/$id/data" ] && [ -n "$(ls -A "packages/$id/data" 2>/dev/null)" ] \
            || die "packages/$id/data is empty — stage it (ci/scripts/stage-payload.sh) or --exclude $id"
    fi
    if [ -d "packages/$id/data" ]; then
        cp -pR "packages/$id/data" "$PAYLOAD/data/$id"
    fi
done
sort -t "$TAB" -k1,1nr "$BUILD/components.unsorted" | cut -f2- > "$PAYLOAD/components.tsv"
# Dependencies must be in the installer too.
while IFS="$TAB" read -r id name def forced deps; do
    for d in $(echo "$deps" | tr ',' ' '); do
        case " $INCLUDED " in *" $d "*) ;; *) die "$id depends on $d, which is excluded" ;; esac
    done
done < "$PAYLOAD/components.tsv"
cut -f1,2 "$PAYLOAD/components.tsv" | sed 's/^/   /' >&2

cp shell-installer/install.sh shell-installer/uninstall.sh shell-installer/lib.sh "$PAYLOAD/"
chmod +x "$PAYLOAD/install.sh" "$PAYLOAD/uninstall.sh"

# macOS build host: no extended attributes / AppleDouble files in the archive
# (GNU tar on the target would warn about every one of them).
export COPYFILE_DISABLE=1
command -v xattr >/dev/null 2>&1 && xattr -cr "$PAYLOAD" 2>/dev/null || true

# ---------------------------------------------------------------------------
# makeself
# ---------------------------------------------------------------------------
# --keep-umask: extracted files keep their modes (makeself's default umask 077
# would make the installed applications private to the user's group bits).
# --nox11: never spawn an xterm. --sha256: integrity check before extraction.
log "makeself (gzip) -> ${NAME}.run"
"$MS_DIR/makeself.sh" --gzip --sha256 --nox11 --keep-umask --tar-quietly \
    "$PAYLOAD" "$DIST/${NAME}.run" "FrugalEDA ${BASE_VERSION} installer (${PLATFORM})" ./install.sh
chmod +x "$DIST/${NAME}.run"

( cd "$DIST" && { sha256sum "${NAME}.run" 2>/dev/null || shasum -a 256 "${NAME}.run"; } > "checksums-${PLATFORM}.txt" )
[ -f "artifacts/bom-${PLATFORM}.txt" ] && cp "artifacts/bom-${PLATFORM}.txt" "$DIST/"

log "Installer ready"
ls -lh "$DIST/${NAME}.run" "$DIST/checksums-${PLATFORM}.txt"
