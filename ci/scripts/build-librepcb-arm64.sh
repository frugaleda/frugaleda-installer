#!/usr/bin/env bash
#
# build-librepcb-arm64.sh — build LibrePCB <LIBREPCB_VERSION> for linux-aarch64
# from its official upstream tag and publish it in this project's mirror
# registry, next to the mirrored official binaries (design §5):
#
#   librepcb-mirror/<v>/librepcb-<v>-linux-aarch64.tar.gz
#   librepcb-mirror/<v>/sha256sums-linux-aarch64.txt
#
# LibrePCB ships no official linux-aarch64 binary. The tarball reproduces the
# layout of the official linux-x86_64 one (checked on 2.1.1):
#
#   librepcb-<v>-linux-aarch64/
#     bin/librepcb  bin/librepcb-cli  bin/qt.conf
#     lib/          (Qt, OpenCASCADE, other non-system libraries)
#     plugins/      (platforms, xcbglintegrations, imageformats, ...)
#     share/  translations/
#
# The build follows upstream's own CI (ci/install_occ.sh, ci/build_librepcb.sh
# and ci/build_linux_portables.sh at the tag): OpenCASCADE (OCCT) built from
# source with upstream's recipe when LIBREPCB_ARM64_OPENCASCADE=ON (no aarch64
# package in CentOS Stream 9 / EPEL 9), CMake + Ninja install into an
# AppDir, then linuxdeploy + linuxdeploy-plugin-qt make it portable (library
# bundling with linuxdeploy's system-library exclude list, Qt plugins,
# qt.conf, RPATH). Only the AppDir's usr/ is kept, as upstream does for its
# portable tarball.
#
# Built on CentOS Stream 9 (glibc 2.34) so that the same tarball runs on both
# ubuntu2404-arm64 (glibc 2.39) and centos9-arm64 — same idea as upstream's
# EL-built x86_64 tarball. Verified on both distros by the
# test:librepcb:{ubuntu2404,centos9}-arm64 jobs (ci/scripts/check-librepcb-bundle.sh).
#
# Skips everything when the tarball is already in the registry, unless
# LIBREPCB_ARM64_REBUILD=1 (a re-upload of the same file name supersedes the
# previous one: the registry serves the most recent file).
#
# Usage (from the repository root, normally run by ci/mirror-librepcb.yml):
#   ci/scripts/build-librepcb-arm64.sh
#
# Inputs: ci/components.yml — LIBREPCB_VERSION, LIBREPCB_GIT_URL,
# LIBREPCB_RUST_VERSION, LIBREPCB_ARM64_OPENCASCADE (ON|OFF),
# LIBREPCB_OCCT_TAG, LIBREPCB_OCCT_SHA256, LIBREPCB_MIRROR_PACKAGE. Build
# prerequisites (compilers, Qt6, GLU, ...) are
# installed by the CI job. Uploading relies on CI_API_V4_URL, CI_PROJECT_ID,
# CI_JOB_TOKEN (see ci-upload.sh).
#
# Copyright (C) 2025-2026 SEFIRA.
# SPDX-License-Identifier: Apache-2.0
# Developed by the FrugalEDA team at SEFIRA

set -euo pipefail
# pipefail + set -e: never pipe into a reader that stops early (head, grep -q,
# awk ...exit): the writer then dies of SIGPIPE, the pipeline fails with 141
# and the script stops silently — only once the output is long enough
# (seen 2026-09-28). Use 'sed -n 1p' (reads everything), a here-string or a file.

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
cd "$ROOT"
# shellcheck source=lib.sh
source ci/scripts/lib.sh
# shellcheck source=load-components.sh
source ci/scripts/load-components.sh

VER="${LIBREPCB_VERSION:?LIBREPCB_VERSION must be pinned in ci/components.yml}"
OCC="${LIBREPCB_ARM64_OPENCASCADE:-ON}"
REG="${LIBREPCB_MIRROR_PACKAGE}"
PKG="librepcb-${VER}-linux-aarch64"
ASSET="${PKG}.tar.gz"
SUMS="sha256sums-linux-aarch64.txt"   # name read back by stage-payload.sh librepcb_sums()

case "$OCC" in ON|OFF) ;; *) die "LIBREPCB_ARM64_OPENCASCADE must be ON or OFF (got '$OCC')" ;; esac
[ "$(uname -m)" = "aarch64" ] || die "must run on an aarch64 host (got $(uname -m))"

# The upload goes to THIS project; installer builds read LIBREPCB_MIRROR_PROJECT.
# Say so loudly if they differ (the build would succeed, the installer would not find it).
if [ -n "${CI_PROJECT_PATH:-}" ] && [ "${CI_PROJECT_PATH//\//%2F}" != "$LIBREPCB_MIRROR_PROJECT" ]; then
    warn "uploading to ${CI_PROJECT_PATH}, but LIBREPCB_MIRROR_PROJECT=${LIBREPCB_MIRROR_PROJECT}: installer builds will NOT read this upload"
fi

if [ "${LIBREPCB_ARM64_REBUILD:-0}" != 1 ] && gl_file_exists "$CI_PROJECT_ID" "$REG" "$VER" "$ASSET"; then
    log "${REG}/${VER}/${ASSET} already published — nothing to do (set LIBREPCB_ARM64_REBUILD=1 to rebuild)"
    exit 0
fi

# ---------------------------------------------------------------------------
# 0. Build host prerequisites — everything steps 5-6 rely on is checked HERE,
#    so a missing piece fails in seconds, not after the one-hour build.
# ---------------------------------------------------------------------------
log "Checking build host prerequisites"
for t in patchelf Xvfb objdump file rpm; do
    command -v "$t" >/dev/null 2>&1 || die "$t not found (installed by the CI job: patchelf, xorg-x11-server-Xvfb, binutils, file; rpm: EL build host)"
done
export QMAKE="${QMAKE:-$(command -v qmake6 || echo /usr/lib64/qt6/bin/qmake)}"
[ -x "$QMAKE" ] || die "qmake for Qt6 not found (QMAKE=$QMAKE) — needed by linuxdeploy-plugin-qt"
info "QMAKE=$QMAKE ($("$QMAKE" -query QT_VERSION))"
QT_PLUGINS="$("$QMAKE" -query QT_INSTALL_PLUGINS)"

# Image format plugins beyond Qt's built-in gif/ico/jpeg (icns, tga, tiff,
# wbmp, webp), shipped by the official tarball: package qt6-qtimageformats.
# linuxdeploy-plugin-qt deploys the whole imageformats folder, with the
# libraries these plugins need (libtiff, libwebp, ...).
for p in libqtiff.so libqwebp.so; do
    [ -e "$QT_PLUGINS/imageformats/$p" ] || die "$QT_PLUGINS/imageformats/$p not found (package qt6-qtimageformats)"
done

# Qt's own translations (qtbase_*.qm): linuxdeploy-plugin-qt copies them from
# QT_INSTALL_TRANSLATIONS into translations/, as in the official tarball. It
# silently deploys nothing when the folder is empty — which is what container
# images give by default (RPM %_install_langs limited to C.utf8 drops %lang
# files, so qt6-qttranslations installs without its .qm files).
QT_TR="$("$QMAKE" -query QT_INSTALL_TRANSLATIONS)"
ls "$QT_TR"/qtbase_*.qm >/dev/null 2>&1 \
    || die "no qtbase_*.qm in $QT_TR (qt6-qttranslations missing, or installed with RPM %_install_langs restricted — see ci/mirror-librepcb.yml)"
info "Qt translations: $(ls "$QT_TR"/qtbase_*.qm | wc -l) qtbase_*.qm in $QT_TR"

# Unneeded Qt SQL drivers must be gone before linuxdeploy (step 5 removes
# them there — NOT here: Qt6Sql's CMake package references every installed
# driver, so removing them before the build breaks the configure step).
# Removing them edits the build host's Qt, which is only done in CI (throw-away
# container); elsewhere the build stops now rather than after the build.
SQLDRV="$QT_PLUGINS/sqldrivers"
UNWANTED_SQL=()
for d in ibase mimer mysql oci odbc psql; do
    [ -e "$SQLDRV/libqsql$d.so" ] && UNWANTED_SQL+=("$SQLDRV/libqsql$d.so")
done
if [ ${#UNWANTED_SQL[@]} -gt 0 ] && [ "${CI:-}" != true ]; then
    die "remove these Qt SQL drivers from the build Qt after building, before linuxdeploy (as upstream does), or run in CI: ${UNWANTED_SQL[*]}"
fi

WORK="$ROOT/.stage/librepcb-arm64"
SRC="$WORK/src"; BUILD="$WORK/build"; APPDIR="$WORK/AppDir"; TOOLS="$WORK/tools"; OUT="$WORK/out"
OCC_ROOT="$WORK/occ"   # OCCT install prefix (ON only)
rm -rf "$WORK"; mkdir -p "$TOOLS" "$OUT"

# ---------------------------------------------------------------------------
# 1. Sources: tag + submodules (test data and GoogleTest skipped: BUILD_TESTS=OFF)
# ---------------------------------------------------------------------------
log "Cloning LibrePCB ${VER}"
git clone --depth 1 --branch "$VER" "$LIBREPCB_GIT_URL" "$SRC"
SUBMODULES=$(git -C "$SRC" config -f .gitmodules --get-regexp '\.path$' | awk '{print $2}' \
             | grep -vxE 'tests/data|libs/googletest')
# shellcheck disable=SC2086
git -C "$SRC" submodule update --init --recursive --depth 1 -- $SUBMODULES
info "commit: $(git -C "$SRC" rev-parse HEAD)"

# ---------------------------------------------------------------------------
# 2. Rust toolchain (Slint, via corrosion) — same version as upstream's CI
# ---------------------------------------------------------------------------
if ! command -v cargo >/dev/null 2>&1; then
    log "Installing Rust ${LIBREPCB_RUST_VERSION} (rustup, minimal profile)"
    curl -fsSL https://sh.rustup.rs | sh -s -- -y --profile minimal --default-toolchain "$LIBREPCB_RUST_VERSION"
    # shellcheck disable=SC1091
    source "$HOME/.cargo/env"
fi
info "$(rustc --version); $(cargo --version)"

# ---------------------------------------------------------------------------
# 3. OpenCASCADE from source (upstream LibrePCB's ci/install_occ.sh recipe:
#    DataExchange module only — its dependencies are pulled in by OCCT's own
#    CMake — no Draw/Visualization/TBB/VTK, shared libraries)
# ---------------------------------------------------------------------------
OCC_CMAKE_ARGS=()
if [ "$OCC" = ON ]; then
    log "Building OpenCASCADE ${LIBREPCB_OCCT_TAG}"
    curl -fsSL -o "$WORK/occ.tar.gz" "https://github.com/Open-Cascade-SAS/OCCT/archive/refs/tags/${LIBREPCB_OCCT_TAG}.tar.gz"
    echo "${LIBREPCB_OCCT_SHA256}  $WORK/occ.tar.gz" | sha256sum --check - || die "OCCT tarball checksum mismatch"
    tar -xzf "$WORK/occ.tar.gz" -C "$WORK"
    OCC_SRC=$(find "$WORK" -maxdepth 1 -type d -name 'OCCT-*' | sed -n 1p)
    [ -n "$OCC_SRC" ] || die "OCCT source folder not found after extraction"
    cmake -S "$OCC_SRC" -B "$WORK/occ-build" -G Ninja \
        -DCMAKE_BUILD_TYPE=Release \
        -DINSTALL_DIR="$OCC_ROOT" \
        -DBUILD_LIBRARY_TYPE=Shared \
        -DBUILD_DOC_Overview=0 \
        -DBUILD_MODULE_ApplicationFramework=0 \
        -DBUILD_MODULE_DataExchange=1 \
        -DBUILD_MODULE_Draw=0 \
        -DBUILD_MODULE_FoundationClasses=0 \
        -DBUILD_MODULE_ModelingAlgorithms=0 \
        -DBUILD_MODULE_ModelingData=0 \
        -DBUILD_MODULE_Visualization=0 \
        -DUSE_DRACO=0 -DUSE_FREEIMAGE=0 -DUSE_FREETYPE=0 -DUSE_GLES2=0 -DUSE_OPENGL=0 \
        -DUSE_OPENVR=0 -DUSE_RAPIDJSON=0 -DUSE_TBB=0 -DUSE_TK=0 -DUSE_VTK=0
    cmake --build "$WORK/occ-build"
    cmake --install "$WORK/occ-build"
    # OCCT's licence (LGPL 2.1 + exception) goes into the bundle's
    # share/doc/opencascade/ (step 5), like the licences of the system libraries.
    mkdir -p "$WORK/occ-licenses"
    find "$OCC_SRC" -maxdepth 1 -type f \( -iname 'LICENSE*' -o -iname '*EXCEPTION*' \) -exec cp {} "$WORK/occ-licenses/" \;
    [ -n "$(ls -A "$WORK/occ-licenses")" ] || die "no licence file found at the top of the OCCT sources"
    rm -rf "$WORK/occ-build" "$OCC_SRC" "$WORK/occ.tar.gz"
    OCC_LIBDIR=$(dirname "$(find "$OCC_ROOT" -name 'libTKernel.so*' | sed -n 1p)")
    [ -d "$OCC_LIBDIR" ] || die "OCCT libraries not found under $OCC_ROOT"
    info "OCCT installed: $OCC_ROOT (libraries in ${OCC_LIBDIR#$OCC_ROOT/})"
    # find_package(OpenCASCADE CONFIG) in LibrePCB's FindOpenCascade.cmake
    OCC_CMAKE_ARGS=(-DCMAKE_PREFIX_PATH="$OCC_ROOT")
    # linuxdeploy (step 5) must resolve the libTK* dependencies
    export LD_LIBRARY_PATH="$OCC_LIBDIR${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
fi

# ---------------------------------------------------------------------------
# 4. Build + install into the AppDir
# ---------------------------------------------------------------------------
log "Configuring (Qt6, OpenCASCADE ${OCC})"
cmake -S "$SRC" -B "$BUILD" -G Ninja ${OCC_CMAKE_ARGS[@]+"${OCC_CMAKE_ARGS[@]}"} \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX="$APPDIR/usr" \
    -DCMAKE_INSTALL_LIBDIR=lib \
    -DBUILD_TESTS=OFF \
    -DUSE_OPENCASCADE="$OCC" \
    -DLIBREPCB_ENABLE_DESKTOP_INTEGRATION=1 \
    -DLIBREPCB_BUILD_AUTHOR="FrugalEDA CI (${CI_PROJECT_URL:-local build})"
# CMAKE_INSTALL_LIBDIR=lib: GNUInstallDirs picks lib64 on EL, but the portable
# layout (and linuxdeploy's usr/lib) is lib/.

log "Building"
cmake --build "$BUILD"
cmake --install "$BUILD"

# ---------------------------------------------------------------------------
# 5. Make it portable (linuxdeploy + Qt plugin), as upstream does
# ---------------------------------------------------------------------------
log "Deploying with linuxdeploy"
for t in linuxdeploy/linuxdeploy/releases/download/continuous/linuxdeploy-aarch64.AppImage \
         linuxdeploy/linuxdeploy-plugin-qt/releases/download/continuous/linuxdeploy-plugin-qt-aarch64.AppImage; do
    curl -fsSL -o "$TOOLS/$(basename "$t")" "https://github.com/$t"
    chmod +x "$TOOLS/$(basename "$t")"
done
# Unneeded Qt SQL drivers (list from step 0) removed now that the build no
# longer needs Qt's CMake packages, as upstream's build_linux_portables.sh
# does: otherwise linuxdeploy-plugin-qt bundles them with their client
# libraries (MariaDB, Firebird, PostgreSQL, ODBC, LDAP, Kerberos, ...).
# LibrePCB only uses SQLite.
if [ ${#UNWANTED_SQL[@]} -gt 0 ]; then
    rm -f "${UNWANTED_SQL[@]}"
    info "removed unneeded Qt SQL drivers: ${UNWANTED_SQL[*]##*/}"
fi
export PATH="$TOOLS:$PATH"                 # linuxdeploy finds its Qt plugin in PATH
export APPIMAGE_EXTRACT_AND_RUN=1          # no FUSE in CI containers
export LD_LIBRARY_PATH="$APPDIR/usr/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"   # LibrePCB's own shared libs (upstream does the same)
# OpenSSL is dlopen'ed by Qt's TLS plugin: invisible to ldd, so named explicitly (as upstream).
SSL_ARGS=()
for l in libssl.so.3 libcrypto.so.3; do
    p=$(find /usr/lib64 /usr/lib -maxdepth 1 -name "$l" 2>/dev/null | sed -n 1p)
    [ -n "$p" ] && SSL_ARGS+=(--library "$p") || warn "$l not found — not bundled"
done
linuxdeploy-aarch64.AppImage --appdir "$APPDIR" --plugin qt ${SSL_ARGS[@]+"${SSL_ARGS[@]}"}

mv "$APPDIR/usr" "$OUT/$PKG"
D="$OUT/$PKG"

# Normalise the RUNPATH of every bundled ELF file: a portable bundle may only
# search inside itself ($ORIGIN-relative entries). linuxdeploy keeps entries
# baked in at link time and only appends its own, which left two defects
# (seen 2026-09-27):
#  - lib/liblibrepcbslint.so (Rust cdylib, Slint Qt backend) carries the
#    build host's Qt directory (/usr/lib64) BEFORE $ORIGIN — its direct
#    dependencies then resolve from the host whenever it has them;
#  - plugins/platformthemes/libqxdgdesktopportal.so had no RUNPATH at all
#    (Qt libs "not found" on Ubuntu).
# So: absolute entries are dropped, and Qt plugins get $ORIGIN/../../lib as
# in the official tarball.
while IFS= read -r -d '' f; do
    rp=$(patchelf --print-rpath "$f" 2>/dev/null) || continue   # not an ELF file
    new=""
    IFS=: read -r -a entries <<< "$rp"
    for e in ${entries[@]+"${entries[@]}"}; do
        case "$e" in '$ORIGIN'*|'${ORIGIN}'*) new="${new:+$new:}$e" ;; esac
    done
    case "$f" in "$D"/plugins/*/*.so)
        case ":$new:" in *':$ORIGIN/../../lib:'*) ;; *) new="\$ORIGIN/../../lib${new:+:$new}" ;; esac ;;
    esac
    [ "$new" = "$rp" ] && continue
    if [ -n "$new" ]; then patchelf --set-rpath "$new" "$f"; else patchelf --remove-rpath "$f"; fi
    info "RUNPATH fixed: ${f#$D/} ('${rp}' -> '${new}')"
done < <(find "$D/bin" "$D/lib" "$D/plugins" -type f \( -perm -u+x -o -name '*.so*' \) -print0)

# Licence files of everything bundled from the build host, in
# share/doc/<package>/, as the official tarball does (its Debian-based
# linuxdeploy copies /usr/share/doc/<package>/copyright; on EL nothing is
# copied, so they come from the RPM database here). For each bundled library
# or Qt plugin, the package owning its source file, then the first of:
#   a) that package's licence files (%license, or %doc COPYING/LICENSE/...);
#   b) the same from its installed sibling packages (same source RPM): EL
#      often ships the licence in one subpackage only (qt6-qtbase-gui ->
#      qt6-qtbase, pcre2 -> pcre2-syntax, libgomp -> libgcc, ...);
#   c) LICENSE-INFO: the package's declared licence, URL and source RPM, when
#      no binary package of that source ships a licence text (libxcb,
#      sqlite-libs, ... — checked on the CS9 repositories 2026-09-28).
# Packages preinstalled in the container image lost their %doc/%license
# files (tsflags=nodocs): in CI they are reinstalled with documentation first.
# Files not owned by a package were built here: OpenCASCADE (licence kept in
# step 3) and LibrePCB itself.
lic_list() {   # <package> — licence files the package declares (installed or not)
    { rpm -qL "$1" 2>/dev/null; rpm -qd "$1" 2>/dev/null | grep -iE '/(copying|licen[cs]e|copyright)[^/]*$'; } \
        | grep '^/' | sort -u || true
}
declare -A PKG_OF_SRPM=() LIC_PKGS=()
while IFS=$'\t' read -r name srpm; do
    [ -n "$srpm" ] || continue
    PKG_OF_SRPM[$srpm]="${PKG_OF_SRPM[$srpm]:-} $name"
done < <(rpm -qa --qf '%{NAME}\t%{SOURCERPM}\n')
while IFS= read -r -d '' f; do
    rel=${f#$D/}
    case "$rel" in
        lib/*)     src="/usr/lib64/${rel#lib/}" ;;
        plugins/*) src="$QT_PLUGINS/${rel#plugins/}" ;;
        *)         continue ;;
    esac
    pkg=$(rpm -qf --qf '%{NAME}\n' "$src" 2>/dev/null | sed -n 1p) || continue
    [ -n "$pkg" ] && LIC_PKGS[$pkg]=1
done < <(find "$D/lib" "$D/plugins" -type f -name '*.so*' -print0)
candidates() {   # <package> — the package, then its installed siblings
    local srpm; srpm=$(rpm -q --qf '%{SOURCERPM}\n' "$1" 2>/dev/null | sed -n 1p || true)
    printf '%s\n' "$1"
    [ -n "$srpm" ] || return 0   # (an empty key is a fatal "bad array subscript")
    for s in ${PKG_OF_SRPM[$srpm]:-}; do [ "$s" = "$1" ] || printf '%s\n' "$s"; done
}
if [ "${CI:-}" = true ]; then
    REINSTALL=()
    for pkg in "${!LIC_PKGS[@]}"; do
        for c in $(candidates "$pkg"); do
            for lf in $(lic_list "$c"); do
                [ -f "$lf" ] || { REINSTALL+=("$c"); break; }
            done
        done
    done
    if [ ${#REINSTALL[@]} -gt 0 ]; then
        mapfile -t REINSTALL < <(printf '%s\n' "${REINSTALL[@]}" | sort -u)
        info "reinstalling with documentation (licence files dropped by the image): ${REINSTALL[*]}"
        dnf -y -q --setopt=tsflags= --setopt=strict=0 reinstall "${REINSTALL[@]}" >/dev/null \
            || warn "dnf reinstall reported errors (packages no longer in the repositories keep no licence text)"
    fi
fi
mkdir -p "$D/share/doc"
NO_TEXT=()
for pkg in "${!LIC_PKGS[@]}"; do
    dest="$D/share/doc/$pkg"; n=0
    for c in $(candidates "$pkg"); do
        for lf in $(lic_list "$c"); do
            [ -f "$lf" ] || continue
            mkdir -p "$dest"; cp "$lf" "$dest/"; n=$((n + 1))
        done
        [ "$n" -eq 0 ] || break
    done
    if [ "$n" -eq 0 ]; then
        mkdir -p "$dest"
        rpm -q --qf 'Package:    %{NAME}-%{VERSION}-%{RELEASE}\nLicense:    %{LICENSE}\nURL:        %{URL}\nSource RPM: %{SOURCERPM}\n' "$pkg" > "$dest/LICENSE-INFO" || true
        echo "No binary package of this source RPM ships a licence text (CentOS Stream 9)." >> "$dest/LICENSE-INFO"
        NO_TEXT+=("$pkg")
    fi
done
if [ "$OCC" = ON ]; then
    mkdir -p "$D/share/doc/opencascade"
    cp "$WORK/occ-licenses"/* "$D/share/doc/opencascade/"
fi
info "licence files: $(find "$D/share/doc" -type f | wc -l) files for ${#LIC_PKGS[@]} packages$([ "$OCC" = ON ] && echo ' + OpenCASCADE')"
[ ${#NO_TEXT[@]} -eq 0 ] || info "declared licence only (LICENSE-INFO, no text in any binary package): ${NO_TEXT[*]}"

# ---------------------------------------------------------------------------
# 6. Verify before publishing (layout parity with the official tarball, no
#    missing library, binaries actually start)
# ---------------------------------------------------------------------------
log "Verifying ${PKG}"
# check_runpaths <bundle-root> — prints offenders, returns 1 if any.
check_runpaths() {
    local root="$1" libreal f dyn n needs rp dir ok bad=0
    libreal=$(cd "$root/lib" && pwd -P)
    while IFS= read -r -d '' f; do
        dyn=$(objdump -p "$f" 2>/dev/null) || continue          # not an ELF file
        rp=$(awk '($1=="RUNPATH"||$1=="RPATH") && !f {print $2; f=1}' <<< "$dyn")
        case ":$rp" in *:/*)                                    # absolute entry = host path
            printf '%s: RUNPATH="%s" searches the host (absolute entry)\n' "${f#$root/}" "$rp" >&2
            bad=1 ;;
        esac
        needs=""
        for n in $(printf '%s\n' "$dyn" | awk '$1=="NEEDED"{print $2}'); do
            [ -e "$root/lib/$n" ] && needs="$needs $n"
        done
        [ -n "$needs" ] || continue
        ok=0
        local IFS=:
        for dir in $rp; do
            dir=${dir//\$\{ORIGIN\}/$(dirname "$f")}; dir=${dir//\$ORIGIN/$(dirname "$f")}
            [ -d "$dir" ] && [ "$(cd "$dir" && pwd -P)" = "$libreal" ] && ok=1
        done
        unset IFS
        if [ "$ok" = 0 ]; then
            printf '%s: needs%s, RUNPATH="%s"\n' "${f#$root/}" "$needs" "$rp" >&2
            bad=1
        fi
    done < <(find "$root/bin" "$root/lib" "$root/plugins" -type f \( -perm -u+x -o -name '*.so*' \) -print0)
    return "$bad"
}
unset LD_LIBRARY_PATH
for f in bin/librepcb bin/librepcb-cli bin/qt.conf lib plugins/platforms/libqxcb.so share/librepcb; do
    [ -e "$D/$f" ] || { find "$D" -maxdepth 2 >&2; die "missing $f (layout differs from the official x86_64 tarball)"; }
done
ls "$D"/translations/qtbase_*.qm >/dev/null 2>&1 \
    || die "no translations/qtbase_*.qm (Qt's own translations, shipped by the official tarball; package qt6-qttranslations)"
for p in libqtiff.so libqwebp.so; do
    [ -e "$D/plugins/imageformats/$p" ] || die "plugins/imageformats/$p not bundled (shipped by the official tarball)"
done
[ -n "$(find "$D/share/doc" -type f -print -quit)" ] || die "no licence file in share/doc/ (the official tarball ships them)"
FILE_INFO=$(file "$D/bin/librepcb")
case "$FILE_INFO" in *aarch64*) ;; *) die "bin/librepcb is not an aarch64 binary: $FILE_INFO" ;; esac

if [ "$OCC" = ON ]; then
    ls "$D"/lib/libTK*DESTEP* >/dev/null 2>&1 || die "OpenCASCADE=ON but no libTK*DESTEP* bundled in lib/"
    info "OpenCASCADE libraries bundled: $(ls "$D"/lib/libTK* | wc -l)"
fi

# "Not missing" (ldd, in the runtime check at the end) is not enough on this build host: its own Qt6 (and other
# -devel libraries) in /usr/lib64 silently satisfy a dependency whose bundled
# copy is unreachable (that hid the RUNPATH defect above; Ubuntu then reported
# "not found"). Checked on DIRECT dependencies only: every bundled file that
# NEEDs a library present in lib/ must have a RUNPATH/RPATH entry that leads
# to lib/. (Not ldd: ldd lists the whole tree, including the dependencies of
# the system libraries linuxdeploy deliberately leaves out — freetype ->
# libbz2 etc. resolve from the system, by design, as in the official tarball.)
# Also fails on any absolute RUNPATH entry: it would search the host first.
check_runpaths "$D" || die "bundled files cannot reach lib/ through their RUNPATH (see above)"
info "RUNPATH: every direct dependency on a bundled library resolves into lib/"

# glibc baseline actually required (must be <= 2.34 for centos9-arm64).
GLIBC_MAX=$(find "$D/bin" "$D/lib" "$D/plugins" -type f \( -perm -u+x -o -name '*.so*' \) -exec objdump -T {} + 2>/dev/null \
            | grep -oE 'GLIBC_[0-9]+\.[0-9]+' | sort -t. -k2 -n -u | tail -n1)
info "highest glibc symbol version required: ${GLIBC_MAX:-unknown}"

# Runtime check, the same one the test jobs run on each target distro: no
# missing library, start-up under Xvfb (as upstream's build_linux_portables.sh
# does), and every bundled library actually loaded from the bundle. This build
# host has its own Qt6 in /usr/lib64, so it is the harshest place for that
# last check.
ci/scripts/check-librepcb-bundle.sh "$D"

# ---------------------------------------------------------------------------
# 7. Package + publish
# ---------------------------------------------------------------------------
log "Packaging ${ASSET}"
tar -C "$OUT" -czf "$OUT/$ASSET" "$PKG"
( cd "$OUT" && sha256sum "$ASSET" > "$SUMS" )
cat "$OUT/$SUMS"
ls -lh "$OUT/$ASSET"

ci/scripts/ci-upload.sh "$REG" "$VER" "$ASSET" "$OUT/$ASSET"
ci/scripts/ci-upload.sh "$REG" "$VER" "$SUMS"  "$OUT/$SUMS"
log "LibrePCB ${VER} linux-aarch64 published in ${REG}/${VER}/"
