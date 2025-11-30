# Manual to create FrugalEDA installers

**v0.1 – 28.09.2025**

**v0.2 – 28.11.2025**

This repository contains the source codes to build installers for the **FrugalEDA** software suite. Executables are also available in the Gitlab Releases for **MacOSX**, **Linux Ubuntu 24.04** and **Windows 11** Operating Systems.

The releases contain the executables as well as the zipped source codes for the OS mentioned above. Each **FrugalEDA installers** release is organized into a folder named after its version (e.g., `v0.1`,`v0.2`, etc.). 

Note that release *v0.1* allows to make installers for Windows 11 and two MacOSX systems only.

---

## Procedure to create the installer

The FrugalEDA installers make use of the *QtInstallerFramework*. To fabricate an installer for your own machine, proceed as follows:

1. install *QtInstallerFramework* from the [Qt website](https://www.qt.io). Once this is done you should see a *QtInstallerFramework* folder in the *Tools* folder of the *Qt* directory you chose upon installation, as shown below.

   <img src="./assets/binarycreator-folder.png" alt="binarycreator folder" style="zoom:30%;"/>
2. We will use the ***binarycreator*** executable to fabricate the installer. You must configure your system so that the path to the *bin* folder shown above is recognized. The version of *Qt* and *QtFrameworkInstaller* folder names may vary depending on your specific installation.
3. Pull from [Gitlab](https://gitlab.com/frugaleda/frugaleda-installers) the full repository on the machine where you want to create the ***FrugalEDA*** installer. Note that only MacOSX and Windows platforms are available for v0.1 release.Linux Ubuntu is supported from v0.2.
4. In this folder there are three empty folders where you need to place the executables that will be automatically installed when you run the installer. You must zip the executables before placing them in their respective data folders. The three empty folders are:
   1. packages/l2spice/data
   2. packages/librepcb/data
   3. packages/qtgrace/data
5. To ease things there are four folders inside the *binaries-for-installers* folder which already contain the zip executables for four OS. They may work for newer versions of OS as well. If not, and also for other OS, you will need to download them from internet if available, or compile and zip them yourself.
   The executable versions of ***LibrePCB*** are available [here](https://librepcb.org/download). The source code of ***L2SPICE*** is available [here](https://gitlab.com/frugaleda/L2SPICE). You can compile it with Qt. However ***L2SPICE*** executables are also available as releases for four OS (Linux, MacosX intel and ARM, and Windows). Finally the sources and binaries of ***QtGrace*** are on this [website](https://sourceforge.net/projects/qtgrace/files/).
6. For each of the three software, place the zipped content of the data folder corresponding to the OS of your machine inside the corresponding empty data folder of each package. Once done, you should see something like this (done on MacOSX14.7.6 Sonoma, Intel processor):

   <img src="./assets/installer-folder.png" alt="installer folder" style="zoom:30%;"/>
7. Create the installer with the command below from the main folder of ***FrugalEDA installers***:
   1. on Linux Ubuntu 24.04 with *Terminal* window:  `binarycreator --config config/config.xml --packages packages --verbose FrugalEDA-ubuntu-24.04-aarch64-v0.2.run`
   2. on MacOSX with *Terminal* window: `binarycreator --config config/config.xml --packages packages --verbose FrugalEDA-macosx-sonoma-14.x-intel-v0.2.app` with Intel processor, or:
      `binarycreator --config config/config.xml --packages packages --verbose FrugalEDA-macosx-sequioa-15.6-arm-v0.2.app`  with silicon processor (M1, M2, ...)
   3. on Windows 11 with PowerShell: `binarycreator --config config/config.xml --packages packages --verbose FrugalEDA-windows11-v0.2.exe`
8. Your installer should appear as an executable in the main folder of ***FrugalEDA installers***. You can now click on it to perform installation of the FrugalEDA software suite. Refer to the [FrugalEDA documentation](https://frugaleda.gitlab.io) to learn how to proceed with the installation.

---

## License

The **FrugalEDA installers** project is released under the [MIT](https://www.mit.edu/~amini/LICENSE.md) license.
