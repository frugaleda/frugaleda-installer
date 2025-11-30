const CONFIG_AND_WORKSPACE_EXIST = "1";
const CONFIG_WITHOUT_WORKSPACE = "2";
const CONFIG_AND_WORKSPACE_DONT_EXIST = "3";

function readLibrepcbWorkspacePath(librepcbInitConfigPath) {    
    var fileExists = installer.fileExists(librepcbInitConfigPath);    
    if (!fileExists) {
        return null;
    }
    
    try {
        let result;

        if (systemInfo.kernelType === "winnt") { // Windows
            result = installer.execute("powershell", ["-Command", "Get-Content", librepcbInitConfigPath]);
        } else {
            result = installer.execute("sh", ["-c", "cat '" + librepcbInitConfigPath + "'"]);
        }

        var content = "";
        if (result && typeof result === "string") {
            content = result;
        } else if (result && result.length > 0) {
            if (result[1] && typeof result[1] === "string") {
                content = result[1];
            } else if (result[0] && typeof result[0] === "string") {
                content = result[0];
            }
        }
        
        if (content) {
            var lines = content.split('\n');            
            for (var i = 0; i < lines.length; i++) {
                if (lines[i].indexOf("most_recently_used=") === 0) {
                    var workspacePath = lines[i].split("=")[1];
                    if (workspacePath) {
                        workspacePath = workspacePath.replace(/^\s+|\s+$/g, ''); // trim whitespace
                        return workspacePath;
                    }
                }
            }
        }
    } catch (e) {
        print("=== DEBUG: Error reading LibrePCB.ini config file: " + e);
    }
    return null;
}

function showCustomPage(show, installer) {
    var component = installer.componentByName("superconductors");
    if (show && component.installationRequested()) {
        installer.addWizardPage(component, "InstallationSummaryPage", QInstaller.InstallationFinished);
    } else {
        var component = installer.componentByName("superconductors");
        installer.removeWizardPage(component, "InstallationSummaryPage");
    }
}

function Controller() {}

Controller.prototype.IntroductionPageCallback = function() {    
    var startpage = gui.pageWidgetByObjectName("IntroductionPage");
    if (startpage) {
        startpage.MessageLabel.setText(
            "Welcome to FrugalEDA Bundle Installer!\n\n" +
            "It will install a FrugalEDA folder containing:\n" +
            "- the LibrePCB schematic editor along with a library of Superconductors component symbols;\n" +
            "- the L2Spice netlist converter between LibrePCB netlists and SPICE netlists;\n" +
            "- QtGrace for 2D-plots of simulation data and sophisticated post-processing.\n"
        );
    }
};

Controller.prototype.ComponentSelectionPageCallback = function() {
    showCustomPage(false, installer);
    
    let librepcbConfigPath = "";

    if (systemInfo.kernelType === "winnt") { // Windows
        librepcbConfigPath = installer.value("HomeDir") + "/AppData/Roaming/LibrePCB";
    } else { // MacOS or Linux
        librepcbConfigPath = installer.value("HomeDir") + "/.config/librepcb.org";
    }
    
    const librepcbConfigFile = librepcbConfigPath + "/LibrePCB.ini";
    var configExists = installer.fileExists(librepcbConfigFile);
    
    var workspacePath = installer.value("HomeDir") + "/LibrePCB-Workspace";
    var workspaceCase = CONFIG_AND_WORKSPACE_DONT_EXIST;
   
    if (configExists) {
        var existingWorkspacePath = readLibrepcbWorkspacePath(librepcbConfigFile);
        workspacePath = existingWorkspacePath;
		workspaceCase = CONFIG_WITHOUT_WORKSPACE;
        
        if (existingWorkspacePath && installer.fileExists(existingWorkspacePath)) {
            workspaceCase = CONFIG_AND_WORKSPACE_EXIST;
        }
    }
    installer.setValue("workspacePath", workspacePath);
    installer.setValue("workspaceCase", workspaceCase);
    installer.setValue("librepcbConfigPath", librepcbConfigPath);
    installer.setValue("librepcbConfigFile", librepcbConfigFile);    
};

Controller.prototype.LicenseAgreementPageCallback = function() {
    showCustomPage(true, installer);

    var licensepage = gui.pageWidgetByObjectName("LicenseAgreementPage");
    if (licensepage) {
        licensepage.AcceptLicenseLabel.setText("Please accept the package licenses to proceed.");
    }
};

Controller.prototype.DynamicInstallationSummaryPageCallback = function()
{    
    var page = gui.currentPageWidget();
    var textBrowser = page.findChild("textBrowser");
    
    if (textBrowser) {
        var workspaceCase = installer.value("workspaceCase");
        var workspacePath = installer.value("workspacePath");
        var fallbackPath = installer.value("fallbackPath");
        var examplesFallbackPath = installer.value("examplesFallbackPath");
        var InstallLibrary = installer.value("InstallLibrary");
        
        var message = "<html><body>";
        switch (workspaceCase) {
            case CONFIG_AND_WORKSPACE_EXIST:
                message += "<p>Detected existing workspace:<br>" +
                    "<span style='color: yellow; font-weight: bold;'>" + workspacePath + "</span></p>";
                break;
            case CONFIG_WITHOUT_WORKSPACE:
                message += "<p>An existing LibrePCB config was found but with invalid workspace.<br>" +
                    "A new workspace was created at:<br><span style='color: yellow; font-weight: bold;'>" + workspacePath + "</span></p>";
                break;
            case CONFIG_AND_WORKSPACE_DONT_EXIST:
                message += "<p>A new LibrePCB workspace was created at:<br>" +
                "<span style='color: yellow; font-weight: bold;'>" + workspacePath + "</span></p>";
                break;
            default:
                message += "<p>Workspace information not available.</p>";
                break;
        }
        
        if (InstallLibrary === "true") {
            var libDest = installer.value("libDest");
            var examplesDest = installer.value("examplesDest");
            message += "<p>The Superconductors library has been installed to the LibrePCB workspace at:<br>" +
                "<span style='color: yellow; font-weight: bold;'>" + libDest + "</span> .</p>";
			message += "<p>LibrePCB examples have also been placed to the LibrePCB workspace at:<br>" +
                "<span style='color: yellow; font-weight: bold;'>" + examplesDest + "</span> .</p>";
            message += "<p><b>Run LibrePCB to see the new examples and library.</b></p>";
        } else {
            message += "<p>LibrePCB workspace directory was not found at:<br><span style='color: yellow; font-weight: bold;'>" +
                workspacePath + "</span></p>";
            message += "<p>The library has been extracted to:<br><span style='color: yellow; font-weight: bold;'>" + 
                fallbackPath + "</span></p>";
			message += "<p>LibrePCB examples have been extracted to:<br><span style='color: yellow; font-weight: bold;'>" + 
                examplesFallbackPath + "</span></p>";
            message += "<p><b>To finish installation:</b><br>" +
                "1. Launch LibrePCB to create the workspace (if not already done).<br>" +
                "2. Move the contents of the library folder above into:<br>" +
                "&nbsp;&nbsp;&nbsp;<b>~/LibrePCB-Workspace/data/libraries/local</b><br>" +
                "3. Move the librePCB examples into:<br>" +
                "&nbsp;&nbsp;&nbsp;<b>~/LibrePCB-Workspace/projects/Examples</b><br>" +
				"4. Run LibrePCB.<br>" +
                "Refer to the README file in the extracted folder for details.</p>";
        }
           
        message += "</body></html>";
        
        textBrowser.html = message;
    }
};

Controller.prototype.FinishedPageCallback = function() {
    var endpage = gui.pageWidgetByObjectName("FinishedPage"); 
    if (endpage) {
        var message = "<html><body>";
        
        if (installer.isUninstaller()) {
            // UNINSTALL MESSAGE
            message += "<h3><b>FrugalEDA has been successfully uninstalled!</b></h3>";
            message += "<p>Thank you for using FrugalEDA.</p>";
            message += "<p>Your LibrePCB workspace and personal files have been preserved.</p>";
            message += "<p>If you installed the Superconductors library, you may want to manually remove it from:<br>";
            message += "<span style='color: yellow; font-weight: bold;'>~/LibrePCB-Workspace/data/libraries/local</span></p>";
			message += "<p>LibrePCB examples may also be removed from:<br>";
			message += "<span style='color: yellow; font-weight: bold;'>~/LibrePCB-Workspace/projects/Examples</span></p>";
            message += "<p>We hope FrugalEDA was useful for your projects!</p>";
            
        } else {
            // INSTALL MESSAGE
            message += "<h3><b>Thank you for installing FrugalEDA!</b></h3>";
            message += "<p>FrugalEDA bundles open-source tools to support a unified workflow. " +
                       "The open source L2Spice project is born at " +
                        "<a href='https://www.univ-smb.fr'>University Savoie Mont Blanc</a> and developed from 2023 " +
                        "till early 2024 through an initial support by the Office of the Director of " +
                        "National Intelligence (ODNI), Intelligence Advanced Research Projects Activity (IARPA) " +
                        "as part of the ColdFlux/<a href='https://www.iarpa.gov/research-programs/supertools'>SuperTools</a> project.</p>";
            message += "<p>Since 2025 L2Spice is embedded in the open source FrugalEDA project for Education " +
                        "and Research purposes developed by the French <a href='https://sefira.org'>SEFIRA</a> Society under " +
                        "the highly permissive MIT License. It is funded through the <a href='https://nlnet.nl/core'>NGI0 Core</a> " +
                        "Fund, a fund established by NLnet with financial support from the European Commission's " +
                        "<a href='https://ngi.eu'>Next Generation Internet</a> programme, under the aegis of " +
                        "<a href='https://commission.europa.eu/about-european-commission/departments-and-executive-agencies/communications-networks-content-and-technology_en'>DG Communications Networks, Content and Technology</a> under grant " +
                        "agreement No <a href='https://cordis.europa.eu/project/id/101092990'>101092990</a>.</p>";
            message += "<p><b>Copyright (C) 2025 FrugalEDA developers.</b></p>";    
            message += "<p><b>The FrugalEDA folder is directly accessible from the link below:</b></p>";    
        }                    
        
        message += "</body></html>"; 
        endpage.MessageLabel.setText(message);
    }
};
