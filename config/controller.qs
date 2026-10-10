/*
 * FrugalEDA installer - wizard control script (Qt Installer Framework).
 *
 * Responsibilities
 *   - Linux: install per user in ~/FrugalEDA (no root).
 *   - Detect the LibrePCB configuration and workspace BEFORE anything is
 *     installed, and publish the result as installer values consumed by the
 *     component scripts (superlibre, librepcb, core):
 *         librepcb.configDir / librepcb.configFile   LibrePCB.ini location
 *         librepcb.workspacePath                     resolved workspace path
 *         librepcb.workspaceCase                     WS_EXISTS | WS_CONFIG_ONLY | WS_NONE
 *         frugaleda.configDir / frugaleda.configFile FrugalEDA.ini location
 *   - Wizard texts (introduction, licence, summary, finished).
 *
 * LibrePCB.ini location (Qt IniFormat; Qt uses the organisation DOMAIN only on
 * macOS, the organisation NAME elsewhere):
 *     macOS    ~/.config/librepcb.org/LibrePCB.ini
 *     Linux    ~/.config/LibrePCB/LibrePCB.ini
 *     Windows  %APPDATA%\LibrePCB\LibrePCB.ini
 * Key read: [workspaces] most_recently_used=<path>
 *
 * FrugalEDA.ini (written by the core component, read by L2SPICE / JOINUS-D):
 *     macOS/Linux  ~/.config/FrugalEDA/FrugalEDA.ini
 *     Windows      %APPDATA%\FrugalEDA\FrugalEDA.ini
 *
 * Copyright (C) 2025-2026 SEFIRA.
 * SPDX-License-Identifier: Apache-2.0
 * Developed by the FrugalEDA team at SEFIRA
 */

var WS_EXISTS = "1";        // LibrePCB.ini found and its workspace exists
var WS_CONFIG_ONLY = "2";   // LibrePCB.ini found but its workspace is missing
var WS_NONE = "3";          // no LibrePCB.ini: new workspace at ~/LibrePCB-Workspace

var OS = {
    isWindows: systemInfo.kernelType === "winnt",
    isMac: systemInfo.kernelType === "darwin",
    isLinux: systemInfo.kernelType === "linux"
};

function homeDir() {
    return installer.value("HomeDir");
}

// %APPDATA% on Windows (falls back to the conventional location).
function appDataDir() {
    var v = installer.environmentVariable("APPDATA");
    if (!v || v === "") v = homeDir() + "/AppData/Roaming";
    return v.replace(/\\/g, "/");
}

function librepcbConfigDir() {
    if (OS.isWindows) return appDataDir() + "/LibrePCB";
    if (OS.isMac) return homeDir() + "/.config/librepcb.org";
    return homeDir() + "/.config/LibrePCB";
}

function frugaledaConfigDir() {
    if (OS.isWindows) return appDataDir() + "/FrugalEDA";
    return homeDir() + "/.config/FrugalEDA";
}

// Parse "[workspaces] most_recently_used=<path>" from LibrePCB.ini.
// Returns the path or "" when absent.
function readMostRecentWorkspace(iniPath) {
    if (!installer.fileExists(iniPath)) return "";
    var content = "";
    try {
        content = installer.readFile(iniPath, "UTF-8");
    } catch (e) {
        console.log("FrugalEDA: cannot read " + iniPath + ": " + e);
        return "";
    }
    var lines = content.split(/\r?\n/);
    var inSection = false;
    for (var i = 0; i < lines.length; i++) {
        var line = lines[i].replace(/^\s+|\s+$/g, "");
        if (line.charAt(0) === "[") {
            inSection = (line === "[workspaces]");
            continue;
        }
        if (inSection && line.indexOf("most_recently_used=") === 0) {
            return line.substring("most_recently_used=".length).replace(/^\s+|\s+$/g, "");
        }
    }
    return "";
}

// Resolve the LibrePCB workspace situation and publish it as installer values.
function detectLibrepcbWorkspace() {
    var configDir = librepcbConfigDir();
    var configFile = configDir + "/LibrePCB.ini";
    var workspacePath = homeDir() + "/LibrePCB-Workspace";
    var workspaceCase = WS_NONE;

    if (installer.fileExists(configFile)) {
        var existing = readMostRecentWorkspace(configFile);
        if (existing !== "") {
            workspacePath = existing;
            workspaceCase = installer.fileExists(existing) ? WS_EXISTS : WS_CONFIG_ONLY;
        } else {
            // ini present but no workspace recorded: behave as a fresh install
            workspaceCase = WS_NONE;
        }
    }

    installer.setValue("librepcb.configDir", configDir);
    installer.setValue("librepcb.configFile", configFile);
    installer.setValue("librepcb.workspacePath", workspacePath);
    installer.setValue("librepcb.workspaceCase", workspaceCase);
    installer.setValue("frugaleda.configDir", frugaledaConfigDir());
    installer.setValue("frugaleda.configFile", frugaledaConfigDir() + "/FrugalEDA.ini");

    console.log("FrugalEDA: LibrePCB.ini = " + configFile + " (case " + workspaceCase + "), workspace = " + workspacePath);
}

function componentSelected(name) {
    var c = installer.componentByName(name);
    return c !== null && c.installationRequested();
}

// The installation summary page belongs to the superlibre component; show it
// only when that component is going to be installed.
function syncSummaryPage() {
    var c = installer.componentByName("superlibre");
    if (c === null) return;
    if (c.installationRequested()) {
        installer.addWizardPage(c, "InstallationSummaryPage", QInstaller.InstallationFinished);
    } else {
        installer.removeWizardPage(c, "InstallationSummaryPage");
    }
}

function Controller() {
    if (OS.isLinux) {
        installer.setValue("TargetDir", homeDir() + "/FrugalEDA");
    }
    // Read-only detection; also needed by the uninstaller to tell the user where
    // the SuperLibre library was left.
    detectLibrepcbWorkspace();
}

Controller.prototype.IntroductionPageCallback = function () {
    var page = gui.pageWidgetByObjectName("IntroductionPage");
    if (!page || installer.isUninstaller()) return;
    // Starts with <html>: rendered as rich text (see ReadyForInstallationPageCallback).
    page.MessageLabel.setText(
        "<html><body>" +
        "<p><b>Welcome to the FrugalEDA installer.</b></p>" +
        "<p>FrugalEDA is an open-source suite for designing and simulating superconducting " +
        "electronic circuits, from schematic to verified design. This installer sets up:</p>" +
        "<ul>" +
        "<li><b>LibrePCB</b>, the schematic editor, with <b>SuperLibre</b>, " +
        "the library of superconducting components and simulation commands;</li>" +
        "<li><b>JOINUS-D</b>, which converts schematics to SPICE netlists, runs the simulations, " +
        "and performs margin, yield and optimisation analysis of digital circuits;</li>" +
        "<li><b>L2SPICE</b>, a lightweight converter from LibrePCB schematics to SPICE netlists, " +
        "with built-in simulation and plotting;</li>" +
        "<li><b>FrugalPlot</b>, a viewer for simulation results;</li>" +
        "<li><b>JSIM</b> and <b>JoSIM</b>, the superconducting circuit simulators;</li>" +
        "<li>example circuits to get started.</li>" +
        "</ul>" +
        "<p>SuperLibre is added directly to your LibrePCB workspace: your existing workspace " +
        "is detected automatically, or a new one is created.</p>" +
        "</body></html>"
    );
};

Controller.prototype.LicenseAgreementPageCallback = function () {
    var page = gui.pageWidgetByObjectName("LicenseAgreementPage");
    if (page) page.AcceptLicenseLabel.setText("Please accept the licences of the selected components to continue.");
};

// QtIFW's own "ready" messages embed <br>/<font> tags in a string that does
// not START with a tag, so the label shows them literally. Replace them with
// our own text beginning with <html> (Qt then renders it as rich text).
// QtIFW 4.11 widgets on this page (componentsummary.ui): RemoveAllMsgLabel
// (uninstall), InstallMsgLabel + InstallComponentsTreeview (install).
Controller.prototype.ReadyForInstallationPageCallback = function () {
    var page = gui.pageWidgetByObjectName("ReadyForInstallationPage");
    if (!page) return;
    var target = installer.value("TargetDir");
    var label, html;
    if (installer.isUninstaller()) {
        label = page.findChild("RemoveAllMsgLabel");
        html = "<html><body>" +
            "<p>Setup is now ready to remove FrugalEDA from your computer.</p>" +
            "<p><span style='color: red; font-weight: bold;'>The folder " + target +
            " will be deleted entirely</span>, including everything it contains.</p>" +
            "<p>Your LibrePCB, L2SPICE and JOINUS-D workspaces are kept, including the SuperLibre " +
            "library installed in the LibrePCB workspace.</p>" +
            "</body></html>";
    } else {
        syncSummaryPage();
        label = page.findChild("InstallMsgLabel");
        html = "<html><body>" +
            "<p>Setup is now ready to install FrugalEDA into:<br>" + hl(target) + "</p>";
        if (componentSelected("superlibre")) {
            html += "<p>The SuperLibre library will be placed into the LibrePCB workspace:<br>" +
                hl(installer.value("librepcb.workspacePath")) + "</p>";
        }
        html += "<p>You are installing:</p></body></html>";
    }
    if (label) {
        label.openExternalLinks = true;
        label.setText(html);
    }
};

// Highlighted, clickable folder path: opens Finder / Explorer / the file
// manager. Only works in a QLabel with openExternalLinks (a QTextBrowser treats
// file:// as an internal document and shows a blank page).
function hl(path) {
    return "<a href='file://" + path.replace(/\\/g, "/") + "' style='color: yellow; font-weight: bold;'>" + path + "</a>";
}

// Web link, same yellow as the folder links (Qt's default link blue is hard to
// read on the dark background).
function web(url, text) {
    return "<a href='" + url + "' style='color: yellow;'>" + text + "</a>";
}

// Give a label of a custom page the same font as QtIFW's own page labels.
function matchWizardFont(label) {
    var ref = gui.pageWidgetByObjectName("FinishedPage");
    if (ref && ref.MessageLabel) label.font = ref.MessageLabel.font;
}

// Content of the custom page (packages/superlibre/meta/InstallationSummaryPage.ui).
Controller.prototype.DynamicInstallationSummaryPageCallback = function () {
    var page = gui.currentPageWidget();
    var label = page.findChild("summaryLabel");
    if (!label) return;

    var wsCase = installer.value("librepcb.workspaceCase");
    var ws = installer.value("librepcb.workspacePath");
    var libDest = installer.value("superlibre.workspaceDest");
    var refDest = installer.value("superlibre.referenceDest");

    var html = "<html><body>";
    switch (wsCase) {
        case WS_EXISTS:
            html += "<p>Existing LibrePCB workspace detected:<br>" + hl(ws) + "</p>";
            break;
        case WS_CONFIG_ONLY:
            html += "<p>A LibrePCB configuration was found, but its workspace was missing. " +
                    "It has been created at:<br>" + hl(ws) + "</p>";
            break;
        case WS_NONE:
            html += "<p>No LibrePCB configuration was found. A new workspace has been created at:<br>" + hl(ws) + "</p>";
            break;
        default:
            html += "<p>LibrePCB workspace information is not available.</p>";
    }
    if (libDest) {
        html += "<p>The SuperLibre library has been installed into the workspace:<br>" + hl(libDest) + "</p>";
        html += "<p>A reference copy is kept in the FrugalEDA folder:<br>" + hl(refDest) + "</p>";
        html += "<p><b>Start LibrePCB to use the new library.</b></p>";
    } else {
        html += "<p>The SuperLibre library could not be placed into a workspace. " +
                "It is available in the FrugalEDA folder:<br>" + hl(refDest) + "</p>" +
                "<p><b>To finish:</b> start LibrePCB, create or open a workspace, then copy the " +
                "library folder above into <b>&lt;workspace&gt;/data/libraries/local/</b>.</p>";
    }
    html += "</body></html>";
    matchWizardFont(label);
    label.openExternalLinks = true;
    label.setText(html);
};

Controller.prototype.FinishedPageCallback = function () {
    var page = gui.pageWidgetByObjectName("FinishedPage");
    if (!page) return;
    var libDest = installer.value("superlibre.workspaceDest");
    var html = "<html><body>";
    if (installer.isUninstaller()) {
        html += "<h3>FrugalEDA has been uninstalled.</h3>" +
                "<p>Your LibrePCB, L2SPICE and JOINUS-D workspaces and personal files have been preserved.</p>" +
                "<p>The SuperLibre library was left in the LibrePCB workspace; if you no longer want it, " +
                "delete the <b>Superconductors.lplib</b> folder in:<br>" +
                hl(installer.value("librepcb.workspacePath") + "/data/libraries/local") + "</p>" +
                "<p>Thank you for using FrugalEDA.</p>";
    } else {
        html += "<h3>Thank you for installing FrugalEDA!</h3>" +
                "<p>FrugalEDA folder:<br>" + hl(installer.value("TargetDir")) + "</p>" +
                // README.html is installed by the core component (always installed).
                "<p><b>To get started, open the guide:</b><br>" +
                hl(installer.value("TargetDir") + "/README.html") + "</p>";
        if (libDest) {
            html += "<p>SuperLibre library in the LibrePCB workspace:<br>" + hl(libDest) + "</p>";
        }
        html += "<p>FrugalEDA is an open-source suite for the design of superconducting electronics, " +
                "developed by " + web("https://sefira.org", "SEFIRA") + " for education and research. " +
                "It is funded through the " + web("https://nlnet.nl/core", "NGI0 Core") + " fund established by NLnet " +
                "with financial support from the European Commission's " +
                web("https://ngi.eu", "Next Generation Internet") + " programme, under grant agreement " +
                "No " + web("https://cordis.europa.eu/project/id/101092990", "101092990") + ".</p>" +
                "<p>Documentation: " + web("https://frugaleda.gitlab.io", "frugaleda.gitlab.io") + "</p>" +
                "<p><b>Copyright (C) 2025-2026 SEFIRA and the FrugalEDA developers.</b></p>";
    }
    html += "</body></html>";
    page.MessageLabel.openExternalLinks = true;   // QtIFW leaves it off: links would only be copyable
    page.MessageLabel.setText(html);
    // QtIFW's own "open the install folder" link (macOS): redundant with ours.
    var location = page.findChild("LocationLabel");
    if (location) location.visible = false;
};
