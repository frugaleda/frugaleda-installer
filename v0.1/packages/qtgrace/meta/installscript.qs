function Component() {}

Component.prototype.createOperationsForArchive = function(archive){
    var targetDir = installer.value("TargetDir");
    var targetPath = targetDir + "/QtGrace";
	component.addOperation("Extract", archive, targetPath);
};
