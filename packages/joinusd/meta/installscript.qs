/*
 * Component "joinusd" - JOINUS-D.
 *
 * The application tree (data/JOINUS-D/) is extracted by the default operations into
 * <FrugalEDA>/JOINUS-D/. This script only adds the launchers:
 *   Windows  Start menu shortcut  -> <FrugalEDA>/JOINUS-D/JOINUS-D.exe
 *   Linux    .desktop entry       -> <FrugalEDA>/JOINUS-D/JOINUS-D.sh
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
            root + "/JOINUS-D/JOINUS-D.exe",
            "@StartMenuDir@/JOINUS-D.lnk",
            "workingDirectory=" + root + "/JOINUS-D");
    } else if (systemInfo.kernelType === "linux") {
        component.addOperation("CreateDesktopEntry", "frugaleda-joinusd.desktop",
            "Type=Application\nName=JOINUS-D\nComment=Netlist conversion, simulation and analysis (FrugalEDA)\nExec=\"" + root + "/JOINUS-D/JOINUS-D.sh\"\nTerminal=false\nCategories=Development;Science;Electronics;");
    }
};
