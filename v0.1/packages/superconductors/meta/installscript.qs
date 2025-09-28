const CONFIG_AND_WORKSPACE_EXIST = "1";
const CONFIG_WITHOUT_WORKSPACE = "2";
const CONFIG_AND_WORKSPACE_DONT_EXIST = "3";

function Component(){}

Component.prototype.installationRequested = function() {
    installer.addWizardPage(component, "InstallationSummaryPage", QInstaller.InstallationFinished);
}

Component.prototype.createOperations = function() {
    component.createOperations();
    
    let os = systemInfo.kernelType;
    let workspacePath = installer.value("workspacePath");    
    let workspaceCase = installer.value("workspaceCase");
    if (workspaceCase === CONFIG_AND_WORKSPACE_DONT_EXIST) { 
        let configPath = installer.value("librepcbConfigPath");
		let configFile = installer.value("librepcbConfigFile");
		if (!configPath || !configFile) {
			return;
		}
		component.addOperation("Mkdir", configPath); 
		var configContent = "[workspaces]\nmost_recently_used=" + workspacePath;
	    createFile(component, configFile, configContent, os, "Failed to create LibrePCB config file.");		
	}
    if (workspacePath && !installer.fileExists(workspacePath)) {
        component.addOperation("Mkdir", workspacePath + "/data/libraries/local");
        component.addOperation("Mkdir", workspacePath + "/projects/Examples");
        var libreWorkspaceFile= workspacePath + "/.librepcb-workspace";
        var libreWorkspaceContent = "0.1";
        createFile(component, libreWorkspaceFile, libreWorkspaceContent, os, "Failed to add hidden .librepcb-workspace file in LibrePCB workspace.")
        var libreDataFile= workspacePath + "/data/.librepcb-data";
        var libreDataContent = "1";
        createFile(component, libreDataFile, libreDataContent, os, "Failed to add hidden .librepcb-data file in LibrePCB-Workspace/data workspace.")
    }
};

function createFile(component, path, content, os, errorMessage) {
    if (os === "winnt") {
        let escapedContent = content.replace(/'/g, "''").replace(/"/g, '""');
        let psCommand = `'${escapedContent}' | Out-File -FilePath '${path}' -Encoding UTF8`;
        component.addOperation("Execute", "powershell.exe", "-Command", psCommand, `errormessage=${errorMessage}`);
    } else {
        let command = `printf '%s\n' "${content.replace(/"/g, '\\"')}" > "${path}"`;
        component.addOperation("Execute", "sh", "-c", command, `errormessage=${errorMessage}`);
    }
}


Component.prototype.createOperationsForArchive = function(archive) {
    const workspacePath = installer.value("workspacePath");
    const targetDir = installer.value("TargetDir");
    const fallbackPath = targetDir + "/Superconductors Library";
	const examplesFallbackPath = targetDir + "/LibrePCB examples";
	installer.setValue("fallbackPath", fallbackPath);
	installer.setValue("examplesFallbackPath", examplesFallbackPath);
	var InstallLibrary;
	if (!workspacePath || workspacePath.trim() === "") {
        var InstallLibrary = false;
		installer.setValue("InstallLibrary", InstallLibrary ? "true" : "false");
		if (archive.indexOf("Superconductors.lplib.zip") !== -1) {
			component.addOperation("Extract", archive, fallbackPath);
		} 
		if (archive.indexOf("LibrePCBExamples.zip") !== -1) {
			component.addOperation("Extract", archive, examplesFallbackPath);
		}
        return;
    }

    var InstallLibrary = true;

    const libDest = workspacePath + "/data/libraries/local";
    const examplesDest = workspacePath + "/projects/Examples";
	installer.setValue("libDest", libDest);
	installer.setValue("examplesDest", examplesDest);
    component.addOperation("Mkdir", libDest);
    component.addOperation("Mkdir", examplesDest);
	if (archive.indexOf("Superconductors.lplib.zip") !== -1) {
		component.addOperation("Extract", archive, libDest);
	} 
	if (archive.indexOf("LibrePCBExamples.zip") !== -1) {
		component.addOperation("Extract", archive, examplesDest);
	}
    installer.setValue("InstallLibrary", InstallLibrary ? "true" : "false");
};
