function Component() {}

Component.prototype.createOperationsForArchive = function(archive){
    var targetDir = installer.value("TargetDir");
    var targetPath = targetDir + "/L2SPICE";
    if (systemInfo.kernelType === "winnt") { // Windows
		var targetPath = targetDir;
	} else { //Mac & Linux
		var targetPath = targetDir + "/L2SPICE";
	}
	component.addOperation("Extract", archive, targetPath);
};
