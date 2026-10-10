#!/usr/bin/env bash
#
# test-shell-installer.sh — end-to-end test of a FrugalEDA shell installer
# (.run, Linux arm64) on the machine it targets, before it is published:
#
#   1. install with --yes --accept-licenses into a throw-away HOME, then check
#      the installation folder, FrugalEDA.ini, LibrePCB.ini + workspace (no
#      LibrePCB.ini before: state 3), the SuperLibre copy, the desktop entries
#      (every Exec target exists and is executable) and that the installer's
#      own system-library check found nothing missing;
#   2. the installed LibrePCB passes ci/scripts/check-librepcb-bundle.sh
#      (start-up under Xvfb, bundled libraries loaded from the bundle);
#   3. a second install over the first: the previous one is uninstalled first,
#      the workspace library is kept;
#   4. uninstall.sh --yes: folder, desktop entries and FrugalEDA.ini gone;
#      workspace, SuperLibre copy and LibrePCB.ini kept.
#
# Expects every component of the installer (the default selection). The
# system libraries the applications need must be installed beforehand: that
# list is the documented runtime prerequisite of the platform (CI job).
#
# Usage: ci/scripts/test-shell-installer.sh <frugaleda-installer-...run>
#
# Copyright (C) 2025-2026 SEFIRA.
# SPDX-License-Identifier: Apache-2.0
# Developed by the FrugalEDA team at SEFIRA

set -euo pipefail
# pipefail + set -e: never pipe into a reader that stops early (head, grep -q,
# awk ...exit) — see build-librepcb-arm64.sh. grep -q is used on FILES only.

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
# shellcheck source=lib.sh
source "$ROOT/ci/scripts/lib.sh"

RUN=$(cd "$(dirname "${1:?usage: $0 <installer .run>}")" && pwd)/$(basename "$1")
[ -x "$RUN" ] || die "$RUN is not an executable .run"

WORK=$(mktemp -d "${TMPDIR:-/tmp}/fe-shell-test.XXXXXX")
trap 'rm -rf "$WORK"' EXIT
T="$WORK/tmp"; mkdir -p "$T"
export HOME="$WORK/home"; mkdir -p "$HOME"
P="$HOME/FrugalEDA"
FE_INI="$HOME/.config/FrugalEDA/FrugalEDA.ini"
LP_INI="$HOME/.config/LibrePCB/LibrePCB.ini"
WS="$HOME/LibrePCB-Workspace"
APPS="$HOME/.local/share/applications"
FAILS=0

ok()    { info "ok    $*"; }
bad()   { printf '%s\n' "   FAIL  $*" >&2; FAILS=$((FAILS + 1)); }
check() { local what="$1"; shift; if "$@"; then ok "$what"; else bad "$what"; fi; }
ini_has() { [ -f "$1" ] && grep -q "^$2=" "$1"; }   # <file> <key> (any section)

install_run() {   # <log>
    ( cd "$HOME" && TMPDIR="$T" "$RUN" --noprogress -- --yes --accept-licenses ) > "$1" 2>&1 \
        || { cat "$1" >&2; die "the installer failed (log above)"; }
}

# ---------------------------------------------------------------------------
log "1. Fresh install (no LibrePCB configuration: state 3)"
install_run "$WORK/install1.log"
sed 's/^/   | /' "$WORK/install1.log" >&2
LIB=$(sed -n 's/^library=//p' "$P/.frugaleda/manifest" | sed -n 1p)

for d in LibrePCB JOINUS-D L2SPICE FrugalPlot simulators/JSIM simulators/JoSIM Examples library; do
    check "installed: $d/" test -d "$P/$d"
done
for f in README.html README.md assets/frugaleda-design-flow.png LICENSE.txt NOTICE.txt; do
    check "installed: $f" test -f "$P/$f"
done
check "uninstall.sh"                    test -x "$P/uninstall.sh"
check "link LibrePCB-Workspace"         test "$(readlink "$P/LibrePCB-Workspace")" = "$WS"
check "link JOINUS-Workspace"           test "$(readlink "$P/JOINUS-Workspace")" = "$HOME/JOINUS-Workspace"
check "link L2Spice-Workspace"          test "$(readlink "$P/L2Spice-Workspace")" = "$HOME/L2Spice-Workspace"
for k in root version platform jsim josim jsim_version josim_version workspace library; do
    check "FrugalEDA.ini: $k" ini_has "$FE_INI" "$k"
done
check "FrugalEDA.ini: jsim is executable"  test -x "$(sed -n 's/^jsim=//p' "$FE_INI")"
check "FrugalEDA.ini: josim is executable" test -x "$(sed -n 's/^josim=//p' "$FE_INI")"
check "LibrePCB.ini points to the workspace" test "$(sed -n 's/^most_recently_used=//p' "$LP_INI")" = "$WS"
check "workspace marker .librepcb-workspace" test -f "$WS/.librepcb-workspace"
check "workspace marker data/.librepcb-data" test -f "$WS/data/.librepcb-data"
check "SuperLibre in the workspace"        test -n "$LIB" -a -d "$LIB"
for id in librepcb joinusd l2spice frugalplot; do
    f="$APPS/frugaleda-$id.desktop"
    exe=$(sed -n 's/^Exec="\(.*\)"$/\1/p' "$f" 2>/dev/null || true)
    check "desktop entry $id -> ${exe:-?}" test -n "$exe" -a -x "$exe"
done
check "installer found every system library" grep -q '^System libraries: all present\.' "$WORK/install1.log"

# ---------------------------------------------------------------------------
log "2. Installed LibrePCB runs from the bundle"
if "$ROOT/ci/scripts/check-librepcb-bundle.sh" "$P/LibrePCB"; then ok "check-librepcb-bundle.sh"; else bad "check-librepcb-bundle.sh"; fi

# ---------------------------------------------------------------------------
log "3. Install again over the existing installation (uninstall first)"
install_run "$WORK/install2.log"
check "previous installation detected"  grep -q 'is already installed in' "$WORK/install2.log"
check "previous installation removed"   grep -q '^FrugalEDA has been uninstalled\.' "$WORK/install2.log"
check "reinstalled"                     test -x "$P/LibrePCB/bin/librepcb"
check "existing workspace detected"     grep -q '^Existing LibrePCB workspace detected:' "$WORK/install2.log"

# ---------------------------------------------------------------------------
log "4. Uninstall"
"$P/uninstall.sh" --yes > "$WORK/uninstall.log" 2>&1 || { cat "$WORK/uninstall.log" >&2; die "uninstall.sh failed"; }
sed 's/^/   | /' "$WORK/uninstall.log" >&2
check "installation folder removed"     test ! -e "$P"
check "FrugalEDA.ini removed"           test ! -e "$FE_INI"
check "desktop entries removed"         test -z "$(ls "$APPS"/frugaleda-*.desktop 2>/dev/null)"
check "workspace kept"                  test -f "$WS/.librepcb-workspace"
check "SuperLibre kept in the workspace" test -d "$LIB"
check "LibrePCB.ini kept"               test -f "$LP_INI"

# ---------------------------------------------------------------------------
[ "$FAILS" -eq 0 ] || die "${FAILS} check(s) failed"
log "Shell installer test passed: $(basename "$RUN")"
