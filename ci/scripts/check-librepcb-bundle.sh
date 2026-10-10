#!/usr/bin/env bash
#
# check-librepcb-bundle.sh — runtime check of a portable LibrePCB Linux bundle
# (the layout of the official linux-x86_64 tarball: bin/ lib/ plugins/ ...).
#
#   1. no library "not found" (ldd, every ELF file of the bundle);
#   2. librepcb-cli --version and librepcb --exit-after-startup run under a
#      virtual X server (the bundle ships only the xcb platform plugin, as the
#      official tarball, so QT_QPA_PLATFORM=offscreen cannot be used);
#   3. no library requested by a BUNDLED file is loaded from the host when the
#      bundle has it (dynamic loader trace, LD_DEBUG=libs,files: which file
#      requested each library, where it was loaded from) — i.e. no host copy
#      of Qt, OpenCASCADE, OpenSSL, ... shadows the bundled one, even when the
#      host has its own (the automated form of reading /proc/<pid>/maps).
#      Libraries not in the bundle come from the system by design (GL,
#      X11/xcb, fontconfig, freetype, harfbuzz, ...), and so do THEIR
#      dependencies (freetype -> libbz2 ...), even when lib/ also has a copy:
#      same rule as the official tarball.
#
# Used by build-librepcb-arm64.sh (before publishing) and by the
# test:librepcb:* jobs of ci/mirror-librepcb.yml (published tarball, on each
# target distro).
#
# Usage: ci/scripts/check-librepcb-bundle.sh <bundle-dir>
# Needs: ldd, Xvfb, timeout.
#
# Copyright (C) 2025-2026 SEFIRA.
# SPDX-License-Identifier: Apache-2.0
# Developed by the FrugalEDA team at SEFIRA

set -euo pipefail
# pipefail + set -e: never pipe into a reader that stops early (head, grep -q,
# awk ...exit) — the writer dies of SIGPIPE and the script stops with 141 once
# the output is long (the loader traces are). Read files directly instead.

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
# shellcheck source=lib.sh
source "$ROOT/ci/scripts/lib.sh"

D=$(cd "${1:?usage: $0 <bundle-dir>}" && pwd -P)
[ -x "$D/bin/librepcb" ] && [ -x "$D/bin/librepcb-cli" ] || die "$D is not a LibrePCB bundle (bin/librepcb, bin/librepcb-cli)"
for t in ldd Xvfb timeout; do
    command -v "$t" >/dev/null 2>&1 || die "$t not found"
done
log "Runtime check of ${D}"

# 1. Nothing missing
MISSING=$(find "$D/bin" "$D/lib" "$D/plugins" -type f \( -perm -u+x -o -name '*.so*' \) -print0 \
          | xargs -0 -n1 sh -c 'ldd "$0" 2>/dev/null | grep "not found" | sed "s|^|$0: |"' || true)
if [ -n "$MISSING" ]; then
    printf '%s\n' "$MISSING" >&2
    die "unresolved libraries (see above)"
fi
info "ldd: no missing library"

# 2. Start-up under Xvfb, with the dynamic loader tracing what it loads
TRACE=$(mktemp -d)
Xvfb :99 -screen 0 1280x1024x24 -nolisten tcp >/dev/null 2>&1 &
XVFB_PID=$!
trap 'kill "$XVFB_PID" 2>/dev/null || true; rm -rf "$TRACE"' EXIT
sleep 3
kill -0 "$XVFB_PID" 2>/dev/null || die "Xvfb did not start"
DISPLAY=:99 LD_DEBUG=libs,files LD_DEBUG_OUTPUT="$TRACE/cli" "$D/bin/librepcb-cli" --version \
    || die "librepcb-cli --version failed"
DISPLAY=:99 LD_DEBUG=libs,files LD_DEBUG_OUTPUT="$TRACE/gui" timeout 120 "$D/bin/librepcb" --exit-after-startup \
    || die "librepcb --exit-after-startup failed"
info "librepcb-cli and librepcb start"

# 3. Bundled libraries are loaded from the bundle — checked PER PROCESS: the
#    loader writes one trace file per process (<name>.<pid>), and LibrePCB/Qt
#    start helper programs of the system (e.g. dbus-launch when no session bus
#    is running, as in a container) that inherit LD_DEBUG. Those load their
#    libraries from the system, rightly; merging their trace with LibrePCB's
#    would mix up who loaded what. A process is ours when its main program
#    (the requester of its first dependency: argv[0]) is in the bundle; the
#    others are only listed.
#    Per process: LOADED = every object initialised ("calling init: <path>"),
#    REQ = "<requested name>\t<requester>" for every newly loaded object
#    ("file=<name> [n];  needed by <path>" / "dynamically loaded by <path>").
BAD=""; FROM_SYSTEM=""; OTHERS=""; N_BUNDLE=0; N_PROC=0; QT_OK=0
for tf in "$TRACE"/cli.* "$TRACE"/gui.*; do
    [ -f "$tf" ] || continue
    prog=$(sed -nE '/file=[^ ]+ \[[0-9]+\]; +needed by /{s/.*needed by ([^ ]+) .*/\1/p;q;}' "$tf")
    case "$prog" in
        "$D"/*) ;;
        *) [ -z "$prog" ] || OTHERS="${OTHERS} ${prog##*/}"; continue ;;   # empty: libc-only program (timeout)
    esac
    N_PROC=$((N_PROC + 1))
    sed -nE 's/.*file=([^ ]+) \[[0-9]+\]; +(needed by|dynamically loaded by) ([^ ]+) .*/\1\t\3/p' "$tf" > "$TRACE/req"
    loaded=$(sed -n 's/.*calling init: //p' "$tf" | sort -u)
    grep -q "^$D/.*/libQt6Core\.so\.6$" <<< "$loaded" && QT_OK=1
    while IFS= read -r p; do
        [ -n "$p" ] || continue
        case "$p" in
            "$D"/*) N_BUNDLE=$((N_BUNDLE + 1)); continue ;;
        esac
        n=$(basename "$p")
        if [ -e "$D/lib/$n" ]; then
            req=$(awk -F'\t' -v n="$n" '$1 == n || substr($1, length($1) - length(n)) == "/" n { print $2; exit }' "$TRACE/req")
            case "$req" in
                "$D"/*|"") BAD="${BAD}${prog##*/}: ${p}  (bundled as lib/${n}; requested by ${req:-unknown})"$'\n' ;;
                *)         FROM_SYSTEM="${FROM_SYSTEM}${n}(for ${req##*/})"$'\n' ;;
            esac
        else
            FROM_SYSTEM="${FROM_SYSTEM}${n}"$'\n'
        fi
    done <<< "$loaded"
done
[ "$N_PROC" -gt 0 ] || die "no loader trace of librepcb/librepcb-cli found in $TRACE (LD_DEBUG_OUTPUT not honoured?)"
[ "$QT_OK" = 1 ] || die "the loader trace shows no libQt6Core loaded from the bundle"
if [ -n "$BAD" ]; then
    printf '%s' "$BAD" >&2
    die "bundled libraries were loaded from the HOST instead of the bundle (see above)"
fi
info "checked ${N_PROC} LibrePCB processes: ${N_BUNDLE} loads from the bundle, none shadowed by the host"
info "loaded from the system (not bundled, by design): $(printf '%s' "$FROM_SYSTEM" | sort -u | tr '\n' ' ')"
[ -z "$OTHERS" ] || info "helper programs started meanwhile (system programs, not checked):${OTHERS}"
