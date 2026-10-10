#!/usr/bin/env bash
#
# stage-payload.sh — fetch every FrugalEDA component for one platform and lay
# it out under packages/<component>/data/ in the NORMALISED layout that the
# QtIFW install scripts (and the Linux shell installer) rely on:
#
#   packages/librepcb/data/LibrePCB/            LibrePCB.app | exe tree | portable tree
#   packages/joinusd/data/JOINUS-D/             JOINUS-D.app | exe tree | portable tree
#   packages/l2spice/data/L2SPICE/              L2SPICE.app  | ...
#   packages/frugalplot/data/FrugalPlot/        FrugalPlot.app | ...
#   packages/simulators/data/simulators/JSIM/   jsim_n(.exe) + README/MANUAL/COPYRIGHT/BUILD_INFO
#   packages/simulators/data/simulators/JoSIM/  josim-cli(.exe) + README/LICENSE/BUILD_INFO
#   packages/superlibre/data/Superconductors.lplib/     (extracted twice: workspace + FrugalEDA/library)
#   packages/examples/data/Examples/            (extracted from examples/*.zip, committed)
#   packages/core/data/README.html, README.md, assets/   (from readme/, committed)
#                      LICENSE.txt, NOTICE.txt          (installer licence, committed)
#
# Every data/ folder therefore holds exactly ONE top-level folder named as it
# will appear in the FrugalEDA installation directory, so every component is
# installed by the default QtIFW behaviour "extract to @TargetDir@". Exception:
# core, whose "Getting started" guide sits at the top of the FrugalEDA folder.
#
# Also renders packages/*/meta/package.xml from package.xml.in (resolved
# versions) and writes artifacts/bom-<platform>.txt (bill of materials).
#
# Usage (from the repository root):
#   ci/scripts/stage-payload.sh [--platform <p>] [--only <c1,c2,...>] [--keep-downloads]
#
#   --platform   FrugalEDA platform name (default: host platform)
#   --only       stage only these components (core librepcb superlibre joinusd
#                l2spice frugalplot simulators examples)
#   --keep-downloads   keep .stage/downloads (default: kept; use --clean to purge)
#   --clean      purge .stage/ before staging
#
# Inputs: ci/components.yml (versions, projects) — see load-components.sh for
# the environment override rules, incl. <NAME>_LOCAL for local archives.
#
# Copyright (C) 2025-2026 SEFIRA.
# SPDX-License-Identifier: MIT
# Developed by the FrugalEDA team at SEFIRA

set -euo pipefail

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
cd "$ROOT"
# shellcheck source=lib.sh
source ci/scripts/lib.sh
# shellcheck source=load-components.sh
source ci/scripts/load-components.sh
# shellcheck source=ci-version.sh
source ci/scripts/ci-version.sh

# ---------------------------------------------------------------------------
# Arguments
# ---------------------------------------------------------------------------
PLATFORM="${PLATFORM:-}"
ONLY=""
CLEAN=0
while [ $# -gt 0 ]; do
    case "$1" in
        --platform) PLATFORM="$2"; shift 2 ;;
        --only)     ONLY="$2"; shift 2 ;;
        --clean)    CLEAN=1; shift ;;
        --keep-downloads) shift ;;
        -h|--help)  sed -n '2,40p' "$0"; exit 0 ;;
        *) die "unknown argument: $1" ;;
    esac
done
[ -n "$PLATFORM" ] || PLATFORM=$(detect_platform)
FAMILY=$(os_family "$PLATFORM")
export PLATFORM

STAGE="$ROOT/.stage"
DL="$STAGE/downloads"
[ "$CLEAN" = 1 ] && rm -rf "$STAGE"
mkdir -p "$DL" "$ROOT/artifacts"
BOM="$ROOT/artifacts/bom-${PLATFORM}.txt"
: > "$BOM"

log "Staging FrugalEDA installer ${VERSION_ONLY} payload for ${PLATFORM}"

wanted() { [ -z "$ONLY" ] || printf ',%s,' "$ONLY" | grep -q ",$1,"; }

# bom <component> <version> <asset> <file>
bom() {
    local sum="-"
    [ -f "$4" ] && sum=$(sha256_of "$4")
    printf '%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$sum" >> "$BOM"
}

# reset_data <component> -> prints the fresh data dir
reset_data() {
    local d="$ROOT/packages/$1/data"
    rm -rf "$d"; mkdir -p "$d"; echo "$d"
}

# stage_from_local <local-path> <dest-dir>
# <local-path> is a directory (copied as is; a *.app is placed inside <dest-dir>)
# or an archive (extracted then normalised).
stage_from_local() {
    local src="$1" dest="$2" tmp
    info "LOCAL override: $src"
    [ -e "$src" ] || die "local path not found: $src"
    if [ -d "$src" ]; then
        case "$src" in
            *.app|*.lplib) mkdir -p "$dest"; cp -R "$src" "$dest/" ;;
            *)             mkdir -p "$dest"; cp -R "$src"/. "$dest/" ;;
        esac
    else
        tmp=$(mktemp -d "$STAGE/local.XXXXXX")
        extract_archive "$src" "$tmp"
        strip_single_top_dir "$tmp"
        mkdir -p "$dest"; cp -R "$tmp"/. "$dest/"
        rm -rf "$tmp"
    fi
}

# ---------------------------------------------------------------------------
# Applications (JOINUS-D, L2SPICE, FrugalPlot) — same registry contract
# ---------------------------------------------------------------------------
# stage_app <component> <Folder> <VARPREFIX>
stage_app() {
    local comp="$1" folder="$2" pfx="$3"
    wanted "$comp" || return 0
    local ver project pkg base ext asset sums file data tmp
    project=$(eval "echo \"\${${pfx}_PROJECT}\"")
    pkg=$(eval "echo \"\${${pfx}_PACKAGE}\"")
    ver=$(eval "echo \"\${${pfx}_VERSION:-}\"")
    local localsrc; localsrc=$(eval "echo \"\${${pfx}_LOCAL:-}\"")

    log "$folder"
    data=$(reset_data "$comp")
    if [ -n "$localsrc" ]; then
        stage_from_local "$localsrc" "$data/$folder"
        bom "$comp" "${ver:-local}" "LOCAL:$localsrc" ""
    else
        ver=$(gl_resolve_version "$project" "$pkg" "$ver")
        base="${pkg%-app}"                       # joinus-d-app -> joinus-d
        case "$FAMILY" in
            macos|windows) ext=zip;     sums="checksums-app-${PLATFORM}.txt" ;;
            linux)         ext=tar.gz;  sums="checksums-portable-${PLATFORM}.txt" ;;  # portable tarball (Qt bundled) has its own checksum file, separate from the .deb/.rpm's checksums-app-*.txt
        esac
        asset="${base}-${ver}-${PLATFORM}.${ext}"
        file=$(gl_download_verified "$project" "$pkg" "$ver" "$asset" "$sums" "$DL/$comp")
        tmp=$(mktemp -d "$STAGE/$comp.XXXXXX")
        extract_archive "$file" "$tmp"
        strip_single_top_dir "$tmp"
        mkdir -p "$data/$folder"; cp -R "$tmp"/. "$data/$folder/"
        rm -rf "$tmp"
        bom "$comp" "$ver" "$asset" "$file"
    fi
    clean_tree "$data"
    eval "export ${pfx}_VERSION=\"$ver\""
    info "-> packages/$comp/data/$folder"
}

# ---------------------------------------------------------------------------
# Simulators (JSIM + JoSIM) — flattened: binary + docs + licence only
# ---------------------------------------------------------------------------
# stage_simulator <VARPREFIX> <tarPrefix> <Folder> <binName> <dest-root>
stage_simulator() {
    local pfx="$1" tarpfx="$2" folder="$3" bin="$4" root="$5"
    local project pkg ver asset sums file tmp src dest
    project=$(eval "echo \"\${${pfx}_PROJECT}\"")
    pkg=$(eval "echo \"\${${pfx}_PACKAGE}\"")
    ver=$(eval "echo \"\${${pfx}_VERSION:-}\"")
    local localsrc; localsrc=$(eval "echo \"\${${pfx}_LOCAL:-}\"")
    dest="$root/$folder"; mkdir -p "$dest"
    tmp=$(mktemp -d "$STAGE/$folder.XXXXXX")
    if [ -n "$localsrc" ]; then
        stage_from_local "$localsrc" "$tmp"
        bom "simulators/$folder" "${ver:-local}" "LOCAL:$localsrc" ""
    else
        ver=$(gl_resolve_version "$project" "$pkg" "$ver")
        asset="${tarpfx}-${ver}-${PLATFORM}.tar.gz"
        sums="checksums-${PLATFORM}.txt"
        file=$(gl_download_verified "$project" "$pkg" "$ver" "$asset" "$sums" "$DL/$folder")
        extract_archive "$file" "$tmp"
        bom "simulators/$folder" "$ver" "$asset" "$file"
    fi
    # Binary: wherever the tarball puts it (root or bin/). Keep the platform's
    # real name (jsim_n.exe on Windows) — this is the on-disk install layout.
    src=$(find_binary "$tmp" "$bin" "$bin.exe")
    [ -n "$src" ] || die "$bin not found in the $folder release"
    cp "$src" "$dest/$(basename "$src")"
    chmod +x "$dest/$(basename "$src")"
    copy_first_matching "$tmp" "$dest" 'README*' '*MANUAL*' 'COPYRIGHT*' 'LICENSE*' '*BUILD*INFO*'
    rm -rf "$tmp"
    eval "export ${pfx}_VERSION=\"$ver\""
    info "-> $folder: $(ls "$dest" | tr '\n' ' ')"
}

stage_simulators() {
    wanted simulators || return 0
    log "Simulators"
    local data; data=$(reset_data simulators)
    stage_simulator JSIM  jsim  JSIM  jsim_n    "$data/simulators"
    stage_simulator JOSIM josim JoSIM josim-cli "$data/simulators"
    clean_tree "$data"
}

# ---------------------------------------------------------------------------
# SuperLibre — platform independent zip with Superconductors.lplib/ at top
# ---------------------------------------------------------------------------
stage_superlibre() {
    wanted superlibre || return 0
    log "SuperLibre library"
    local data ver asset file tmp lib
    data=$(reset_data superlibre)
    tmp=$(mktemp -d "$STAGE/superlibre.XXXXXX")
    ver="${SUPERLIBRE_VERSION:-}"
    if [ -n "${SUPERLIBRE_LOCAL:-}" ]; then
        stage_from_local "$SUPERLIBRE_LOCAL" "$tmp"
        bom superlibre "${ver:-local}" "LOCAL:$SUPERLIBRE_LOCAL" ""
    else
        ver=$(gl_resolve_version "$SUPERLIBRE_PROJECT" "$SUPERLIBRE_PACKAGE" "$ver")
        asset="superlibre-${ver}.zip"
        file=$(gl_download_verified "$SUPERLIBRE_PROJECT" "$SUPERLIBRE_PACKAGE" "$ver" "$asset" "checksums.txt" "$DL/superlibre")
        extract_archive "$file" "$tmp"
        bom superlibre "$ver" "$asset" "$file"
    fi
    # Exception to the "folder named as installed" rule: the .lplib sits at the
    # top of data/ because the same archive is extracted TWICE by the install
    # script — into <workspace>/data/libraries/local/ and into @TargetDir@/library/.
    lib=$(find "$tmp" -type d -name '*.lplib' | head -n1)
    [ -n "$lib" ] || die "no *.lplib folder found in the SuperLibre release"
    cp -R "$lib" "$data/$(basename "$lib")"
    rm -rf "$tmp"
    clean_tree "$data"
    export SUPERLIBRE_VERSION="$ver"
    export SUPERLIBRE_FOLDER; SUPERLIBRE_FOLDER=$(basename "$lib")
    info "-> packages/superlibre/data/${SUPERLIBRE_FOLDER}"
}

# ---------------------------------------------------------------------------
# LibrePCB — official upstream file names, from download.librepcb.org or from
# this project's mirror registry (same names + our linux-aarch64 build)
# ---------------------------------------------------------------------------
librepcb_asset() {   # <version> <platform>
    case "$2" in
        macos-arm64)   echo "librepcb-$1-mac-arm64.dmg" ;;
        macos-x64)     echo "librepcb-$1-mac-x86_64.dmg" ;;
        windows-x64)   echo "librepcb-$1-windows-x86_64.zip" ;;
        *-x64)         echo "librepcb-$1-linux-x86_64.tar.gz" ;;
        *-arm64)       echo "librepcb-$1-linux-aarch64.tar.gz" ;;   # built by our mirror job
        *) die "no LibrePCB asset mapping for platform $2" ;;
    esac
}

# Checksum file listing <asset> in the mirror registry. Upstream's
# sha256sums.txt is mirrored unchanged (no aarch64 line); our own
# linux-aarch64 build publishes its checksum separately — see
# ci/scripts/build-librepcb-arm64.sh, which must use the same name.
librepcb_sums() {   # <asset>
    case "$1" in
        *-linux-aarch64.tar.gz) echo "sha256sums-linux-aarch64.txt" ;;
        *)                      echo "sha256sums.txt" ;;
    esac
}

stage_librepcb() {
    wanted librepcb || return 0
    log "LibrePCB ${LIBREPCB_VERSION} (${LIBREPCB_SOURCE})"
    local data ver asset file tmp dir
    data=$(reset_data librepcb)
    ver="${LIBREPCB_VERSION:?LIBREPCB_VERSION must be pinned (no 'latest' for LibrePCB)}"
    tmp=$(mktemp -d "$STAGE/librepcb.XXXXXX")
    if [ -n "${LIBREPCB_LOCAL:-}" ]; then
        stage_from_local "$LIBREPCB_LOCAL" "$tmp"
        bom librepcb "$ver" "LOCAL:$LIBREPCB_LOCAL" ""
    else
        asset=$(librepcb_asset "$ver" "$PLATFORM")
        dir="$DL/librepcb"; mkdir -p "$dir"
        case "$LIBREPCB_SOURCE" in
            upstream)
                case "$PLATFORM" in *-arm64) [ "$FAMILY" != linux ] || die "LibrePCB has no upstream linux-arm64 binary: use LIBREPCB_SOURCE=mirror" ;; esac
                info "download: $asset (upstream)"
                curl -fSL --progress-bar -o "$dir/$asset" "${LIBREPCB_UPSTREAM_URL}/${ver}/${asset}" || die "LibrePCB download failed"
                curl -fsSL -o "$dir/sha256sums.txt" "${LIBREPCB_UPSTREAM_URL}/${ver}/sha256sums.txt" || die "LibrePCB sha256sums.txt download failed"
                verify_sha256 "$dir/$asset" "$dir/sha256sums.txt"
                file="$dir/$asset" ;;
            mirror)
                file=$(gl_download_verified "$LIBREPCB_MIRROR_PROJECT" "$LIBREPCB_MIRROR_PACKAGE" "$ver" "$asset" "$(librepcb_sums "$asset")" "$dir") ;;
            *) die "LIBREPCB_SOURCE must be 'upstream' or 'mirror' (got '$LIBREPCB_SOURCE')" ;;
        esac
        extract_archive "$file" "$tmp"
        bom librepcb "$ver" "$asset" "$file"
    fi
    strip_single_top_dir "$tmp"
    mkdir -p "$data/LibrePCB"; cp -R "$tmp"/. "$data/LibrePCB/"
    rm -rf "$tmp"
    clean_tree "$data"
    info "-> packages/librepcb/data/LibrePCB"
}

# ---------------------------------------------------------------------------
# Examples — committed in git as one zip per LibrePCB project (examples/*.zip,
# same archives as the ones bundled in L2SPICE and JOINUS-D), extracted here
# ---------------------------------------------------------------------------
stage_examples() {
    wanted examples || return 0
    log "Examples (committed zips)"
    local src="$ROOT/examples" data zip found=0
    data=$(reset_data examples)
    for zip in "$src"/*.zip; do
        [ -f "$zip" ] || continue
        extract_archive "$zip" "$data/Examples"
        found=1
    done
    [ "$found" = 1 ] || die "no example archive found in examples/"
    clean_tree "$data"
    clean_librepcb_projects "$data"
    bom examples "$VERSION_ONLY" "examples/" ""
    info "-> packages/examples/data/Examples: $(cd "$data/Examples" && ls | tr '\n' ' ')"
}

# ---------------------------------------------------------------------------
# Core — "Getting started" guide, committed in readme/ (README.html and the
# PNG are built beforehand by ci/scripts/build-readme-html.sh), plus the
# licence and NOTICE of the installer itself (LICENSE.txt, NOTICE.txt)
# ---------------------------------------------------------------------------
stage_core() {
    wanted core || return 0
    log "Getting started guide (committed)"
    local src="$ROOT/readme" data
    for f in README.md README.html assets/frugaleda-design-flow.png; do
        [ -f "$src/$f" ] || die "readme/$f is missing (run ci/scripts/build-readme-html.sh)"
    done
    data=$(reset_data core)
    mkdir -p "$data/assets"
    cp "$src/README.md" "$src/README.html" "$data/"
    cp "$src/assets/frugaleda-design-flow.png" "$data/assets/"
    cp "$ROOT/LICENSE.txt" "$ROOT/NOTICE.txt" "$data/"
    bom core "$VERSION_ONLY" "readme/" ""
    info "-> packages/core/data: $(cd "$data" && ls | tr '\n' ' ')"
}

# ---------------------------------------------------------------------------
# Run
# ---------------------------------------------------------------------------
stage_core
stage_librepcb
stage_superlibre
stage_app joinusd    JOINUS-D   JOINUSD
stage_app l2spice    L2SPICE    L2SPICE
stage_app frugalplot FrugalPlot FRUGALPLOT
stage_simulators
stage_examples

log "Rendering package metadata"
ci/scripts/render-meta.sh

log "Bill of materials -> ${BOM#$ROOT/}"
column -t -s "$(printf '\t')" "$BOM" 2>/dev/null || cat "$BOM"
log "Payload staged for ${PLATFORM}"
