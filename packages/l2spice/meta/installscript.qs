/*
 * Component "l2spice" - L2SPICE.
 *
 * The application tree (data/L2SPICE/) is extracted by the default operations into
 * <FrugalEDA>/L2SPICE/. This script only adds the launchers:
 *   Windows  Start menu shortcut  -> <FrugalEDA>/L2SPICE/L2SPICE.exe
 *   Linux    .desktop entry       -> <FrugalEDA>/L2SPICE/L2SPICE.sh
 *   macOS    nothing (the .app bundle in /Applications/FrugalEDA is indexed by Launchpad)
 *
 * Copyright (C) 2025-2026 SEFIRA.
 * SPDX-License-Identifier: Apache-2.0
 */

function Component() {}

Component.prototype.createOperations = function () {
    component.createOperations();
    var root = installer.value("TargetDir");
    if (systemInfo.kernelType === "winnt") {
        component.addOperation("CreateShortcut",
            root + "/L2SPICE/L2SPICE.exe",
            "@StartMenuDir@/L2SPICE.lnk",
            "workingDirectory=" + root + "/L2SPICE");
    } else if (systemInfo.kernelType === "linux") {
        component.addOperation("CreateDesktopEntry", "frugaleda-l2spice.desktop",
            "Type=Application\nName=L2SPICE\nComment=LibrePCB to SPICE netlist converter (FrugalEDA)\nExec=\"" + root + "/L2SPICE/L2SPICE.sh\"\nTerminal=false\nCategories=Development;Science;Electronics;");
    }
};
