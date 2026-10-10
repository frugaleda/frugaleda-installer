/*
 * Component "librepcb" - LibrePCB (official binaries).
 *
 * The application tree (data/LibrePCB/) is extracted by the default operations
 * into <FrugalEDA>/LibrePCB/. This script only adds the launchers: Windows
 * Start menu shortcut, Linux .desktop entry (macOS: the .app in
 * /Applications/FrugalEDA is indexed by Launchpad). The LibrePCB-Workspace
 * link in the FrugalEDA folder is created by the core component.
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
            root + "/LibrePCB/bin/librepcb.exe",
            "@StartMenuDir@/LibrePCB.lnk",
            "workingDirectory=" + root + "/LibrePCB");
    } else if (systemInfo.kernelType === "linux") {
        component.addOperation("CreateDesktopEntry", "frugaleda-librepcb.desktop",
            "Type=Application\nName=LibrePCB\nComment=Schematic and PCB editor (FrugalEDA)\nExec=\"" + root + "/LibrePCB/bin/librepcb\"\nTerminal=false\nCategories=Development;Science;Electronics;");
    }
};
