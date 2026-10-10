/*
 * Component "frugalplot" - FrugalPlot.
 *
 * The application tree (data/FrugalPlot/) is extracted by the default operations into
 * <FrugalEDA>/FrugalPlot/. This script only adds the launchers:
 *   Windows  Start menu shortcut  -> <FrugalEDA>/FrugalPlot/FrugalPlot.exe
 *   Linux    .desktop entry       -> <FrugalEDA>/FrugalPlot/FrugalPlot.sh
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
            root + "/FrugalPlot/FrugalPlot.exe",
            "@StartMenuDir@/FrugalPlot.lnk",
            "workingDirectory=" + root + "/FrugalPlot");
    } else if (systemInfo.kernelType === "linux") {
        component.addOperation("CreateDesktopEntry", "frugaleda-frugalplot.desktop",
            "Type=Application\nName=FrugalPlot\nComment=Plotting of simulation results (FrugalEDA)\nExec=\"" + root + "/FrugalPlot/FrugalPlot.sh\"\nTerminal=false\nCategories=Development;Science;Electronics;");
    }
};
