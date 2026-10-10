# shellcheck shell=bash
# lib.sh — shared helpers for the FrugalEDA installer build scripts.
# SOURCE this file; do not execute it.
#
# Provides: logging, GitLab generic-registry access (latest-version resolution,
# download + checksum verification), archive extraction with layout
# normalisation, and small file utilities. Everything here is platform-neutral
# (macOS / Linux / Git-Bash) — platform-specific packaging lives in the callers.
#
# Copyright (C) 2025-2026 SEFIRA.
# SPDX-License-Identifier: Apache-2.0
# Developed by the FrugalEDA team at SEFIRA

# ---------------------------------------------------------------------------
# Logging
# ---------------------------------------------------------------------------
# All messages go to stderr so that functions can return values on stdout
# (e.g. `file=$(gl_download_verified ...)`).
log()  { printf '%s\n' "== $*" >&2; }
info() { printf '%s\n' "   $*" >&2; }
warn() { printf '%s\n' "WARNING: $*" >&2; }
die()  { printf '%s\n' "ERROR: $*" >&2; exit 1; }

# ---------------------------------------------------------------------------
# Environment
# ---------------------------------------------------------------------------
API="${CI_API_V4_URL:-https://gitlab.com/api/v4}"

# Authentication header for the GitLab API (array AUTH, empty for public
# projects). GITLAB_TOKEN (private token) or CI_JOB_TOKEN are used when present.
# Kept bash-3.2 compatible (macOS default bash): no mapfile / associative arrays.
AUTH=()
if [ -n "${GITLAB_TOKEN:-}" ]; then
    AUTH=(--header "PRIVATE-TOKEN: ${GITLAB_TOKEN}")
elif [ -n "${CI_JOB_TOKEN:-}" ]; then
    AUTH=(--header "JOB-TOKEN: ${CI_JOB_TOKEN}")
fi

# Host platform in FrugalEDA naming (macos-arm64, macos-x64, ubuntu2404-x64, ...).
detect_platform() {
    local os arch
    os=$(uname -s); arch=$(uname -m)
    case "$arch" in
        arm64|aarch64) arch=arm64 ;;
        x86_64|amd64)  arch=x64 ;;
        *) die "unsupported architecture '$arch'" ;;
    esac
    case "$os" in
        Darwin) echo "macos-${arch}" ;;
        Linux)
            if [ -f /etc/os-release ]; then
                # shellcheck disable=SC1091
                . /etc/os-release
                case "${ID:-}" in
                    ubuntu) echo "ubuntu2404-${arch}" ;;
                    centos|rhel|rocky|almalinux) echo "centos9-${arch}" ;;
                    *) die "unsupported Linux distribution '${ID:-?}' (expected ubuntu or centos)" ;;
                esac
            else
                die "cannot detect Linux distribution (/etc/os-release missing)"
            fi ;;
        MINGW*|MSYS*|CYGWIN*) echo "windows-${arch}" ;;
        *) die "unsupported OS '$os'" ;;
    esac
}

# ---------------------------------------------------------------------------
# QtIFW provisioning (aqtinstall) — macOS/Linux CI runners
# ---------------------------------------------------------------------------
# aqt_ifw_bin <aqt-os> -> prints the QtInstallerFramework bin/ dir on stdout.
#
# Qt's download mirrors are flaky and aqtinstall's bundled py7zr can silently
# produce an incomplete extraction of a truncated mirror archive (directory
# created, binary missing, aqt still exits 0) instead of erroring — hit on
# the FrugalEDA installer's macos-arm64 CI job 2026-09-21: "binarycreator:
# command not found" after aqt install-tool reported success. Same class of
# mirror issue already documented and fixed for Qt itself in
# L2SPICE/JOINUS-D's windows-x64.yml (pin aqtinstall <3.3, force extraction
# via the runner's real 7-Zip with -E 7z, retry transient failures).
aqt_ifw_bin() {
    local aqt_os="$1" dir bc i
    local py="${PYTHON:-python3}"   # override when system python3 is too old for aqtinstall (e.g. CentOS 9's default 3.9)
    command -v 7z >/dev/null 2>&1 || die "7z not found in PATH (needed for 'aqt -E 7z'; install p7zip/7-Zip first)"
    for i in 1 2 3; do
        "$py" -m aqt install-tool "$aqt_os" desktop tools_ifw -E 7z && break
        [ "$i" = 3 ] && die "aqt install-tool $aqt_os desktop tools_ifw failed after 3 attempts"
        warn "aqt install-tool failed (attempt $i/3); retrying in 15s..."
        sleep 15
    done
    dir=$(find "$PWD/Tools" -maxdepth 1 -type d -iname 'QtInstallerFramework*' 2>/dev/null | head -n1)
    if [ -z "$dir" ]; then
        warn "Tools/ after aqt install-tool:"; find "$PWD/Tools" -maxdepth 2 2>/dev/null >&2
        die "QtInstallerFramework tool dir not found under Tools/"
    fi
    # aqt nests a version folder (Tools/QtInstallerFramework/4.11/bin/...,
    # confirmed 2026-09-21), not the flat Tools/QtInstallerFramework/bin/ this
    # originally assumed — maxdepth 3 covers both that layout and a flat one
    # without scanning the whole tree.
    bc=$(find "$dir" -maxdepth 3 -type f -iname 'binarycreator*' 2>/dev/null | head -n1)
    if [ -z "$bc" ]; then
        warn "$dir contents:"; find "$dir" 2>/dev/null >&2
        die "binarycreator not found anywhere under $dir"
    fi
    chmod +x "$bc"
    [ -x "$bc" ] || die "binarycreator at $bc is still not executable after chmod +x"
    dirname "$bc"
}

# os_family <platform> -> macos | windows | linux
os_family() {
    case "$1" in
        macos-*)   echo macos ;;
        windows-*) echo windows ;;
        *)         echo linux ;;
    esac
}

# ---------------------------------------------------------------------------
# Checksums
# ---------------------------------------------------------------------------
sha256_of() {
    if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | awk '{print $1}'
    else shasum -a 256 "$1" | awk '{print $1}'; fi
}

# verify_sha256 <file> <checksum-file>
# The checksum file may list several files; only the line for <file> is used.
verify_sha256() {
    local file="$1" sums="$2" expected actual
    expected=$(grep -E "[[:space:]]\*?$(basename "$file")\$" "$sums" | awk '{print $1}' | head -n1)
    [ -n "$expected" ] || die "no checksum for $(basename "$file") in $(basename "$sums")"
    actual=$(sha256_of "$file")
    [ "$expected" = "$actual" ] || die "checksum mismatch for $(basename "$file"): expected $expected, got $actual"
    info "checksum OK: $(basename "$file")"
}

# ---------------------------------------------------------------------------
# GitLab generic package registry
# ---------------------------------------------------------------------------
# gl_latest_version <project> <package>
# Newest published version whose name starts with "v" (skips aliases such as "latest").
gl_latest_version() {
    local project="$1" pkg="$2"
    curl -fsSL ${AUTH[@]+"${AUTH[@]}"} \
        "${API}/projects/${project}/packages?package_name=${pkg}&order_by=version&sort=desc&per_page=20" \
        | grep -oE '"version":"[^"]+"' | sed -E 's/.*":"//; s/"//' \
        | grep -E '^v[0-9]' | head -n1
}

# gl_resolve_version <project> <package> <pinned-or-empty>
gl_resolve_version() {
    local project="$1" pkg="$2" ver="$3"
    if [ -z "$ver" ]; then
        ver=$(gl_latest_version "$project" "$pkg")
        [ -n "$ver" ] || die "could not resolve the latest version of '${pkg}' in '${project}'; pin it in ci/components.yml"
    fi
    echo "$ver"
}

# gl_file_exists <project> <package> <version> <remote-file>
# True when that file is already published in the generic registry (used by
# the LibrePCB mirror/build jobs to skip work done by an earlier run).
gl_file_exists() {
    local url="${API}/projects/$1/packages/generic/$2/$3/$4" code
    code=$(curl -s -o /dev/null -w '%{http_code}' ${AUTH[@]+"${AUTH[@]}"} "$url")
    [ "$code" = "200" ]
}

# gl_download <project> <package> <version> <remote-file> <dest-path>
gl_download() {
    local project="$1" pkg="$2" ver="$3" remote="$4" dest="$5"
    local url="${API}/projects/${project}/packages/generic/${pkg}/${ver}/${remote}"
    info "download: ${remote}"
    curl -fSL --progress-bar ${AUTH[@]+"${AUTH[@]}"} -o "$dest" "$url" || die "download failed: $url"
}

# gl_download_verified <project> <package> <version> <file> <checksum-file> <dest-dir>
# Downloads <file> and <checksum-file>, verifies, returns the local path on stdout.
gl_download_verified() {
    local project="$1" pkg="$2" ver="$3" file="$4" sums="$5" dir="$6"
    mkdir -p "$dir"
    gl_download "$project" "$pkg" "$ver" "$file" "$dir/$file"
    if gl_download "$project" "$pkg" "$ver" "$sums" "$dir/$sums" 2>/dev/null; then
        verify_sha256 "$dir/$file" "$dir/$sums"
    else
        warn "no checksum file '${sums}' for ${file}; skipping verification"
    fi
    echo "$dir/$file"
}

# ---------------------------------------------------------------------------
# Archives
# ---------------------------------------------------------------------------
# extract_archive <archive> <dest-dir>
# Supports .zip, .tar.gz/.tgz, .tar.xz and .dmg (macOS only; copies the .app).
extract_archive() {
    local archive="$1" dest="$2"
    mkdir -p "$dest"
    case "$archive" in
        *.zip)
            if command -v ditto >/dev/null 2>&1; then ditto -x -k "$archive" "$dest"          # macOS: keeps bundle metadata
            # unzip exit 1 = warnings only, everything extracted (e.g. "appears to use
            # backslashes as path separators": zips made by Windows PowerShell 5.1's
            # Compress-Archive — the apps' Windows packages); >= 2 = real error.
            elif command -v unzip >/dev/null 2>&1; then unzip -q -o "$archive" -d "$dest" || [ $? -eq 1 ] || die "unzip failed on $archive"
            elif command -v 7z >/dev/null 2>&1; then 7z x -y -o"$dest" "$archive" >/dev/null  # Windows runner: no unzip/ditto
            else die "no zip extractor found (need ditto, unzip or 7z)"; fi ;;
        *.tar.gz|*.tgz) tar -xzf "$archive" -C "$dest" ;;
        *.tar.xz)       tar -xJf "$archive" -C "$dest" ;;
        *.dmg)          extract_dmg "$archive" "$dest" ;;
        *) die "unsupported archive type: $archive" ;;
    esac
}

# extract_dmg <dmg> <dest-dir> — mounts the image, copies every *.app, unmounts.
extract_dmg() {
    local dmg="$1" dest="$2" mnt
    command -v hdiutil >/dev/null 2>&1 || die "hdiutil not available: .dmg extraction is macOS only"
    mnt=$(mktemp -d "${TMPDIR:-/tmp}/dmg.XXXXXX")
    hdiutil attach -nobrowse -readonly -quiet -mountpoint "$mnt" "$dmg" || die "cannot mount $dmg"
    local found=0 app
    for app in "$mnt"/*.app; do
        [ -d "$app" ] || continue
        ditto "$app" "$dest/$(basename "$app")"
        found=1
    done
    hdiutil detach -quiet "$mnt" || warn "could not unmount $mnt"
    rmdir "$mnt" 2>/dev/null || true
    [ "$found" = 1 ] || die "no .app bundle found in $dmg"
}

# strip_single_top_dir <dir>
# If <dir> contains exactly one entry and it is a directory (and not a .app
# bundle), move its content up one level. Makes archives with or without a
# wrapping folder land in the same layout.
strip_single_top_dir() {
    local dir="$1" entries only
    entries=$(find "$dir" -mindepth 1 -maxdepth 1 -not -name '.DS_Store' -not -name '__MACOSX' | wc -l | tr -d ' ')
    [ "$entries" = 1 ] || return 0
    only=$(find "$dir" -mindepth 1 -maxdepth 1 -not -name '.DS_Store' -not -name '__MACOSX')
    [ -d "$only" ] || return 0
    case "$only" in *.app) return 0 ;; esac
    local tmp="${dir}.strip.$$"
    mv "$only" "$tmp"
    rm -rf "$dir"
    mv "$tmp" "$dir"
}

# clean_tree <dir> — remove macOS/Finder litter that must never ship.
clean_tree() {
    find "$1" \( -name '.DS_Store' -o -name '__MACOSX' -o -name '._*' -o -name '.fuse_hidden*' \) -prune -exec rm -rf {} + 2>/dev/null || true
}

# clean_librepcb_projects <dir> — remove LibrePCB transient files (lock, per-user
# view settings, autosave/backup copies) left by opening the projects locally.
clean_librepcb_projects() {
    find "$1" \( -name '.lock' -o -name '*.user.lp' -o -name '.autosave' -o -name '.backup' \) -prune -exec rm -rf {} + 2>/dev/null || true
}

# ---------------------------------------------------------------------------
# Files
# ---------------------------------------------------------------------------
# copy_first_matching <src-dir> <dest-dir> <name-pattern>... — best-effort copy of
# top-level files (README, LICENSE, ...) from an unpacked release.
copy_first_matching() {
    local src="$1" dest="$2"; shift 2
    local pat
    for pat in "$@"; do
        find "$src" -maxdepth 1 -type f -iname "$pat" -exec cp {} "$dest/" \; 2>/dev/null || true
    done
}

# find_binary <dir> <name> [<name.exe>] — first matching executable in a tree.
find_binary() {
    local dir="$1"; shift
    local args=() n
    for n in "$@"; do args+=(-o -iname "$n"); done
    find "$dir" -type f \( "${args[@]:1}" \) | head -n1
}
