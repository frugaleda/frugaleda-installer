function Component() {}

Component.prototype.createOperationsForArchive = function(archive) {
    var targetDir = installer.value("TargetDir");
    var targetPath = targetDir + "/LibrePCB";
    component.addOperation("Extract", archive, targetPath);
};

Component.prototype.createOperations = function() {
    component.createOperations();

    var targetDir = installer.value("TargetDir");
    var linkName = targetDir + "/LibrePCB-Workspace"; // alias to LibrePCB-Workspace
    var workspacePath = installer.value("workspacePath");
    if (!installer.fileExists(workspacePath)) {
        component.addOperation("Mkdir", workspacePath);
    }

    if (systemInfo.kernelType === "winnt") {
        let shortcutName = linkName + ".lnk";
        let windowsPath = workspacePath.replace(/\//g, '\\');
        let psCommand = `$WshShell = New-Object -comObject WScript.Shell; $Shortcut = $WshShell.CreateShortcut('${shortcutName}'); $Shortcut.TargetPath = 'explorer.exe'; $Shortcut.Arguments = '"${windowsPath}"'; $Shortcut.Save()`;
        component.addOperation(
            "Execute",
            "powershell.exe", "-Command",
            psCommand,
            "errormessage=Failed to create shortcut to LibrePCB workspace folder on Windows"
        );
    } else {
        component.addOperation(
            "Execute",
            "sh", "-c",
            "ln -s '" + workspacePath + "' '" + linkName + "'",
            "errormessage=Failed to create symbolic link to LibrePCB workspace on Unix"
        );
    }
};
