# shellcheck shell=bash
# lib.sh — install logic of the FrugalEDA shell installer (Linux arm64, where
# Qt ships no Installer Framework). SOURCE this file; do not execute it.
#
# Same logic as the QtIFW installers, written once in bash. Keep
# these in sync with their QtIFW counterparts:
#
#   detection of LibrePCB.ini / workspace, states 1-2-3   config/controller.qs  detectLibrepcbWorkspace()
#   workspace creation, SuperLibre copy, [librepcb]       packages/superlibre/meta/installscript.qs.in
#   FrugalEDA.ini [install], workspace links              packages/core/meta/installscript.qs.in
#   FrugalEDA.ini [simulators]                            packages/simulators/meta/installscript.qs.in
#   .desktop entries (name, comment, Exec)                packages/{librepcb,joinusd,l2spice,frugalplot}/meta/installscript.qs
#   summary / finished texts                              config/controller.qs  *PageCallback
#
# Runs on the target machine (Ubuntu 24.04 / CentOS Stream 9, bash >= 5).
#
# Copyright (C) 2025-2026 SEFIRA.
# SPDX-License-Identifier: Apache-2.0
# Developed by the FrugalEDA team at SEFIRA

# ---------------------------------------------------------------------------
# Messages
# ---------------------------------------------------------------------------
fe_say()  { printf '%s\n' "$*"; }
fe_warn() { printf 'WARNING: %s\n' "$*" >&2; }
fe_die()  { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

# ask_yn <question> <default y|n> — y/n prompt; FE_YES=1 answers "yes".
ask_yn() {
    local q="$1" def="$2" ans hint
    [ "${FE_YES:-0}" = 1 ] && return 0
    [ "$def" = y ] && hint="[Y/n]" || hint="[y/N]"
    while :; do
        printf '%s %s ' "$q" "$hint"
        IFS= read -r ans </dev/tty || fe_die "no answer (not interactive? use --yes --accept-licenses)"
        ans=${ans:-$def}
        case "$ans" in
            [yY]|[yY][eE][sS]) return 0 ;;
            [nN]|[nN][oO])     return 1 ;;
        esac
    done
}

# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------
FE_INI="${HOME}/.config/FrugalEDA/FrugalEDA.ini"
LP_INI="${HOME}/.config/LibrePCB/LibrePCB.ini"
FE_APPS_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/applications"

# ---------------------------------------------------------------------------
# INI files, QSettings-compatible (LibrePCB.ini, FrugalEDA.ini)
# ---------------------------------------------------------------------------
# Line-based: only the one key is touched, the rest of the file (written by
# LibrePCB/QSettings) is kept byte for byte. Values with characters QSettings
# would misread (',' -> list, ';' -> comment, quotes, outer spaces) are
# written quoted with \" and \\ escapes, as QSettings itself does.

ini_quote() {
    local v="$1"
    case "$v" in
        *[,\;\"\\]*|" "*|*" ")
            v=${v//\\/\\\\}; v=${v//\"/\\\"}; printf '"%s"' "$v" ;;
        *) printf '%s' "$v" ;;
    esac
}

ini_unquote() {
    local v="$1"
    case "$v" in
        \"*\") v=${v#\"}; v=${v%\"}; v=${v//\\\"/\"}; v=${v//\\\\/\\} ;;
    esac
    printf '%s' "$v"
}

# ini_get <file> <section> <key> — prints the (unquoted) value, or nothing.
ini_get() {
    [ -f "$1" ] || return 0
    local raw
    raw=$(INI_SEC="[$2]" INI_KEY="$3" awk '
        BEGIN { sec = ENVIRON["INI_SEC"]; key = ENVIRON["INI_KEY"] }
        { line = $0; sub(/\r$/, "", line); t = line; gsub(/^[ \t]+|[ \t]+$/, "", t) }
        t ~ /^\[.*\]$/ { insec = (t == sec); next }
        insec && index(t, key) == 1 {
            rest = substr(t, length(key) + 1)
            if (rest ~ /^[ \t]*=/) { sub(/^[ \t]*=[ \t]*/, "", rest); print rest }
        }' "$1" | sed -n '$p')
    ini_unquote "$raw"
}

# ini_set <file> <section> <key> <value>
ini_set() {
    local file="$1" tmp
    mkdir -p "$(dirname "$file")" || return 1
    [ -f "$file" ] || : > "$file" || return 1
    tmp=$(mktemp "${file}.XXXXXX") || return 1
    # Blank lines inside the target section are held back (awk: blank), so a
    # new key goes right after the last line of the section, not after its
    # trailing blank line — the layout QSettings writes.
    INI_SEC="[$2]" INI_KEY="$3" INI_VAL="$(ini_quote "$4")" awk '
        BEGIN { sec = ENVIRON["INI_SEC"]; key = ENVIRON["INI_KEY"]; val = ENVIRON["INI_VAL"] }
        function iskey(t,  rest) {
            if (index(t, key) != 1) return 0
            rest = substr(t, length(key) + 1); return rest ~ /^[ \t]*=/
        }
        { t = $0; sub(/\r$/, "", t); gsub(/^[ \t]+|[ \t]+$/, "", t) }
        t ~ /^\[.*\]$/ {
            if (insec && !done) { print key "=" val; done = 1 }
            printf "%s", blank; blank = ""
            insec = (t == sec); print; next
        }
        insec && t == "" { blank = blank $0 "\n"; next }
        insec && iskey(t) { printf "%s", blank; blank = ""; if (!done) { print key "=" val; done = 1 }; next }
        { printf "%s", blank; blank = ""; print }
        END {
            if (!done) {
                if (!insec) { if (NR > 0) print ""; print sec }
                print key "=" val
            }
            printf "%s", blank
        }' "$file" > "$tmp" && mv -f "$tmp" "$file" || { rm -f "$tmp"; return 1; }
}

# ini_unset <file> <section> <key> — removes the key, then the section if it
# became empty, then the file if no key is left (as QtIFW's Settings undo).
ini_unset() {
    local file="$1" tmp
    [ -f "$file" ] || return 0
    tmp=$(mktemp "${file}.XXXXXX") || return 1
    INI_SEC="[$2]" INI_KEY="$3" awk '
        BEGIN { sec = ENVIRON["INI_SEC"]; key = ENVIRON["INI_KEY"] }
        { t = $0; sub(/\r$/, "", t); gsub(/^[ \t]+|[ \t]+$/, "", t) }
        t ~ /^\[.*\]$/ { insec = (t == sec) }
        insec && index(t, key) == 1 && substr(t, length(key) + 1) ~ /^[ \t]*=/ { next }
        { print }' "$file" > "$tmp" || { rm -f "$tmp"; return 1; }
    # Drop section headers left without any line before the next header / EOF,
    # and blank lines left at the end: blank lines (pend) and a header (hdr,
    # with the blank lines before it) are held back until a real line follows.
    awk '
        { t = $0; gsub(/^[ \t]+|[ \t]+$/, "", t) }
        t == "" { pend = pend $0 "\n"; next }
        t ~ /^\[.*\]$/ { hdr = $0; hpend = pend; pend = ""; next }
        {
            if (hdr != "") { printf "%s%s\n", hpend, hdr; hdr = ""; hpend = "" }
            printf "%s", pend; pend = ""; print
        }' "$tmp" > "${tmp}.2" && mv -f "${tmp}.2" "$tmp"
    if grep -q '=' "$tmp"; then
        mv -f "$tmp" "$file"
    else
        rm -f "$tmp" "$file"
        rmdir "$(dirname "$file")" 2>/dev/null || true
    fi
}

# ---------------------------------------------------------------------------
# LibrePCB workspace
# ---------------------------------------------------------------------------
WS_EXISTS=1        # LibrePCB.ini found and its workspace exists
WS_CONFIG_ONLY=2   # LibrePCB.ini found but its workspace is missing
WS_NONE=3          # no LibrePCB.ini (or no workspace in it): new workspace at ~/LibrePCB-Workspace

# librepcb_detect — sets WS_CASE and WS_PATH (controller.qs detectLibrepcbWorkspace()).
librepcb_detect() {
    local existing=""
    WS_PATH="$HOME/LibrePCB-Workspace"
    WS_CASE=$WS_NONE
    if [ -f "$LP_INI" ]; then
        existing=$(ini_get "$LP_INI" workspaces most_recently_used)
        if [ -n "$existing" ]; then
            WS_PATH="$existing"
            if [ -e "$existing" ]; then WS_CASE=$WS_EXISTS; else WS_CASE=$WS_CONFIG_ONLY; fi
        fi
    fi
}

# workspace_create <ws> <data-version> — only the 4 entries the installer owns
# Markers are written only when absent: an existing folder at
# ~/LibrePCB-Workspace (state 3 with a leftover workspace) keeps its own.
workspace_create() {
    local ws="$1" dv="$2"
    mkdir -p "$ws/data/libraries/local" "$ws/projects" || return 1
    [ -e "$ws/.librepcb-workspace" ] || printf '%s\n' "0.1" > "$ws/.librepcb-workspace" || return 1
    [ -e "$ws/data/.librepcb-data" ] || printf '%s\n' "$dv" > "$ws/data/.librepcb-data" || return 1
}

# ---------------------------------------------------------------------------
# Install record — read back by uninstall.sh
# ---------------------------------------------------------------------------
# <prefix>/.frugaleda/manifest, one "kind=value" per line:
#   desktop=<.desktop file>     ini=<file>|<section>|<key>
#   workspace=<path>            library=<path>        version=<installer version>
manifest_add() { printf '%s\n' "$1" >> "$FE_MANIFEST"; }

# fe_ini_set <section> <key> <value> — FrugalEDA.ini key, recorded for uninstall.
fe_ini_set() {
    ini_set "$FE_INI" "$1" "$2" "$3" || fe_die "cannot write $FE_INI"
    manifest_add "ini=${FE_INI}|$1|$2"
}

# ---------------------------------------------------------------------------
# Links and desktop entries
# ---------------------------------------------------------------------------
# workspace_link <prefix> <name> <target> — may point to a folder the app has
# not created yet (core installscript.qs.in).
workspace_link() {
    ln -sfn "$3" "$1/$2" || fe_warn "cannot create the link $1/$2"
}

# desktop_entry <id> <name> <comment> <exec>
desktop_entry() {
    local f="$FE_APPS_DIR/frugaleda-$1.desktop"
    mkdir -p "$FE_APPS_DIR" || { fe_warn "cannot create $FE_APPS_DIR"; return 0; }
    cat > "$f" <<EOF || { fe_warn "cannot write $f"; return 0; }
[Desktop Entry]
Type=Application
Name=$2
Comment=$3
Exec="$4"
Terminal=false
Categories=Development;Science;Electronics;
EOF
    manifest_add "desktop=$f"
}

# ---------------------------------------------------------------------------
# System libraries the bundles leave to the distribution (GL, X11/xcb,
# fontconfig, freetype, harfbuzz, dbus, xkbcommon — as the official LibrePCB
# tarball). Package names: the ones proven by the CI test jobs
# (ci/mirror-librepcb.yml test:librepcb:*), plus the libraries older app
# bundles (portable tarballs built before linuxdeploy) left to the system.
# ---------------------------------------------------------------------------
fe_pkg_for() {   # <soname> <apt|dnf>
    local apt dnf
    case "$1" in
        libGL.so.1)                apt=libgl1;                dnf=mesa-libGL ;;
        libEGL.so.1)               apt=libegl1;               dnf=mesa-libEGL ;;
        libOpenGL.so.0)            apt=libopengl0;            dnf=libglvnd-opengl ;;
        libGLX.so.0)               apt=libglx0;               dnf=libglvnd-glx ;;
        libGLdispatch.so.0)        apt=libglvnd0;             dnf=libglvnd ;;
        libX11.so.6)               apt=libx11-6;              dnf=libX11 ;;
        libX11-xcb.so.1)           apt=libx11-xcb1;           dnf=libX11-xcb ;;
        libxcb.so.1)               apt=libxcb1;               dnf=libxcb ;;
        libxcb-render.so.0)        apt=libxcb-render0;        dnf=libxcb ;;
        libxcb-shape.so.0)         apt=libxcb-shape0;         dnf=libxcb ;;
        libxcb-randr.so.0)         apt=libxcb-randr0;         dnf=libxcb ;;
        libxcb-shm.so.0)           apt=libxcb-shm0;           dnf=libxcb ;;
        libxcb-sync.so.1)          apt=libxcb-sync1;          dnf=libxcb ;;
        libxcb-xfixes.so.0)        apt=libxcb-xfixes0;        dnf=libxcb ;;
        libxcb-xkb.so.1)           apt=libxcb-xkb1;           dnf=libxcb ;;
        libxcb-cursor.so.0)        apt=libxcb-cursor0;        dnf=xcb-util-cursor ;;
        libxcb-icccm.so.4)         apt=libxcb-icccm4;         dnf=xcb-util-wm ;;
        libxcb-image.so.0)         apt=libxcb-image0;         dnf=xcb-util-image ;;
        libxcb-keysyms.so.1)       apt=libxcb-keysyms1;       dnf=xcb-util-keysyms ;;
        libxcb-render-util.so.0)   apt=libxcb-render-util0;   dnf=xcb-util-renderutil ;;
        libSM.so.6)                apt=libsm6;                dnf=libSM ;;
        libICE.so.6)               apt=libice6;               dnf=libICE ;;
        libfontconfig.so.1)        apt=libfontconfig1;        dnf=fontconfig ;;
        libfreetype.so.6)          apt=libfreetype6;          dnf=freetype ;;
        libharfbuzz.so.0)          apt=libharfbuzz0b;         dnf=harfbuzz ;;
        libdbus-1.so.3)            apt=libdbus-1-3;           dnf=dbus-libs ;;
        libxkbcommon.so.0)         apt=libxkbcommon0;         dnf=libxkbcommon ;;
        libxkbcommon-x11.so.0)     apt=libxkbcommon-x11-0;    dnf=libxkbcommon-x11 ;;
        libglib-2.0.so.0)          apt=libglib2.0-0t64;       dnf=glib2 ;;
        libpng16.so.16)            apt=libpng16-16t64;        dnf=libpng ;;
        libzstd.so.1)              apt=libzstd1;              dnf=libzstd ;;
        libz.so.1)                 apt=zlib1g;                dnf=zlib ;;
        libdouble-conversion.so.3) apt=libdouble-conversion3; dnf=double-conversion ;;
        libpcre2-16.so.0)          apt=libpcre2-16-0;         dnf=pcre2-utf16 ;;
        libb2.so.1)                apt=libb2-1;               dnf=libb2 ;;
        libmd4c.so.0)              apt=libmd4c0;              dnf=md4c ;;
        *) return 1 ;;
    esac
    if [ "$2" = apt ]; then printf '%s' "$apt"; else printf '%s' "$dnf"; fi
}

# fe_ldd_missing <app dir> <file>... — sonames ldd cannot resolve (recursive),
# with the app's own lib/ in LD_LIBRARY_PATH as its launcher may set it.
fe_ldd_missing() {
    local d="$1" f; shift
    for f in "$@"; do
        LD_LIBRARY_PATH="$d/lib" ldd "$f" 2>/dev/null | awk '/not found/ { print $1 }'
    done | sort -u
}

# runtime_check <name>=<dir>... — per application, the system libraries it
# cannot find:
#   required = what its executables and its X11 display plugin load
#              (ldd resolves the whole chain): the application cannot start;
#   optional = what only other files need (other display plugins, themes,
#              image formats, printing...): only that feature is affected.
# Prints "System libraries: all present." when nothing REQUIRED is missing,
# otherwise a warning per application and the command that installs the
# missing packages. Sets FE_SYSLIBS_OK=1/0. Never fails.
runtime_check() {
    local arg name d f n p tool="" req opt all_req="" pkgs="" unknown="" report="" notes="" ok=""
    local -a entry others
    FE_SYSLIBS_OK=1
    command -v ldd >/dev/null 2>&1 || return 0
    for arg in "$@"; do
        name=${arg%%=*}; d=${arg#*=}
        [ -d "$d" ] || continue
        entry=(); others=()
        while IFS= read -r -d '' f; do
            case "$(LC_ALL=C head -c 4 "$f" 2>/dev/null)" in *ELF) ;; *) continue ;; esac
            case "$f" in
                "$d"/lib/*|"$d"/plugins/*)
                    case "$f" in
                        "$d"/plugins/platforms/libqxcb.so|"$d"/plugins/xcbglintegrations/*) entry+=("$f") ;;
                        *) others+=("$f") ;;
                    esac ;;
                *) [ -x "$f" ] && entry+=("$f") || others+=("$f") ;;
            esac
        done < <(find "$d" -type f \( -perm -u+x -o -name '*.so*' \) -print0)
        req=$(fe_ldd_missing "$d" ${entry[@]+"${entry[@]}"} | tr '\n' ' ')
        opt=""
        for n in $(fe_ldd_missing "$d" ${others[@]+"${others[@]}"}); do
            case " $req " in *" $n "*) ;; *) opt="$opt $n" ;; esac
        done
        opt=${opt# }
        if [ -n "${req// /}" ]; then
            report="${report}  ${name}: missing ${req% }"$'\n'
            all_req="$all_req $req"
        else
            ok="$ok $name"
        fi
        [ -z "${opt// /}" ] || notes="${notes}  ${name}: ${opt% }"$'\n'
    done
    if [ -z "${all_req// /}" ]; then
        fe_say "System libraries: all present."
    else
        FE_SYSLIBS_OK=0
        fe_warn "some applications cannot start: system libraries are missing"
        printf '%s' "$report"
        [ -z "$ok" ] || fe_say "  All present for:${ok}"
        if command -v apt-get >/dev/null 2>&1; then tool=apt; elif command -v dnf >/dev/null 2>&1; then tool=dnf; fi
        for n in $(printf '%s\n' $all_req | sort -u); do
            if [ -n "$tool" ] && p=$(fe_pkg_for "$n" "$tool"); then pkgs="$pkgs $p"; else unknown="$unknown $n"; fi
        done
        pkgs=$(printf '%s\n' $pkgs | sort -u | tr '\n' ' ')
        if [ -n "${pkgs// /}" ]; then
            case "$tool" in
                apt) fe_say "  Install them with:  sudo apt install ${pkgs% }" ;;
                dnf) fe_say "  Install them with:  sudo dnf install ${pkgs% }  (some come from EPEL: sudo dnf install epel-release)" ;;
            esac
        fi
        [ -z "$unknown" ] || fe_say "  Not mapped to a package, look them up for your distribution:${unknown}"
    fi
    if [ -n "$notes" ]; then
        fe_say "Optional features (other display systems, desktop themes, some image formats, printing) would also need:"
        printf '%s' "$notes"
    fi
}
