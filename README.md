# Manual to create a FrugalEDA installer

**v0.1 – 28.09.2025**

This repository contains the source code to fabricate installers for the FrugalEDA software suite for **macOS** and **Windows** systems.
Each installer release is organized into a folder named after its version (e.g., `v0.1`,`v1.0`, `v1.1`, etc.).

Release v0.1 allows to make installers for Windows 11 and two MacOSX systems. 

Next releases will propose installers for Linux distributions as well. 

---

## Procedure to create the installer

The FrugalEDA installers make use of the *QtInstallerFramework*. To fabricate an installer for your own machine, proceed as follows:

1. install *QtInstallerFramework* from the [Qt website](https://www.qt.io). Once this is done you should see a *QtInstallerFramework* folder in the *Tools* folder of the *Qt* directory you chose upon installation, as shown below.

   <img src="./assets/binarycreater-folder.png" alt="binarycreater folder" style="zoom:30%;"/>
2. We will use the ***binarycreator*** executable to fabricate the installer. You must configure your system so that the path to the *bin* folder shown above is recognized. The version of *Qt* and *QtFrameworkInstaller* folder names may vary depending on your specific installation.
3. Download from this repository the *v0.1* folder on the machine where you want to create the ***FrugalEDA*** installer. Only MacOSX and Windows platforms are available for v0.1 release, an installer for Linux will be available in upcoming releases.
4. In this folder there are three empty folders where you need to place the executables that will be automatically installed when you run the installer after creation. You must zip the executables before placing them in their respective data folders. The three empty folders in *v0.1* folder are:
   1. packages/l2spice/data
   2. packages/librepcb/data
   3. packages/qtgrace/data
5. To ease things there are 3 folders named *binaries-for-Apple-intel-Sonoma*, *binaries-for-Apple-silicon-Sequoia* and *binaries-for-windows11* which already contain the zip executables for these three particular systems. They may work for newer versions of OS as well. If not, and also for other OS, you will need to download them from internet if available or compile and zip them yourself.
   The executable versions of ***LibrePCB*** are available [here](https://librepcb.org/download). The source code of ***L2SPICE*** is available [here](https://gitlab.com/frugaleda/L2SPICE). You can compile it with Qt. Finally the sources and binaries of ***QtGrace*** are on this [website](https://sourceforge.net/projects/qtgrace/files/).
6. For each of the three softwares, place the zipped content of the data folder corresponding to the OS of your machine inside the corresponding empty data folder of the *v0.1* folder. Once done, you should see something like this (done on MacOSX14.7.6 Sonoma, Intel processor):

   <img src="./assets/installer-folder.png" alt="installer folder" style="zoom:30%;"/>
7. Create the installer with this command:
   1. on MacOSX with *Terminal* window from within the *v0.1* folder: `binarycreator --config config/config.xml --packages packages --verbose mac-sonoma-intelx86_64-frugalEDA-v0.1.app` with Intel processor, or:
      `binarycreator --config config/config.xml --packages packages --verbose mac-sequioa-arm64-frugalEDA-v0.1.app`  with silicon processor (M1, M2, ...)
   2. on Windows 11 with PowerShell from within the *v0.1* folder: `binarycreator --config config/config.xml --packages packages --verbose pc-win11-frugalEDA-v0.1.exe`
8. Your installer should have been created in the *v0.1* folder. You can now click on it to perform installation of the FrugalEDA suite. Refer to the [manual inside the gitlab folder of FrugalEDA binaries](https://gitlab.com/frugaleda/FrugalEDA-binaries/-/blob/main/v0.1/Getting-started-FrugalEDA-v0.1.pdf?ref_type=heads) to learn how to proceed with the installation.

---

## License

The FrugalEDA installer is released under the [MIT](https://www.mit.edu/~amini/LICENSE.md) license.

## Acknowledgments

**FrugalEDA** bundles open-source tools to support a unified workflow. The open source **L2SPICE** project is born at [University Savoie Mont Blanc](https://www.univ-smb.fr) and developed from 2023  till early 2024 through an initial support by the Office of the Director of National Intelligence (ODNI), Intelligence Advanced Research Projects Activity (IARPA) as part of the ColdFlux/[SuperTools](https://www.iarpa.gov/research-programs/supertools) project.

Since 2025 **L2SPICE** is embedded in the open source **FrugalEDA** project for Education and Research purposes developed by the French *SEFIRA Society* under the highly permissive MIT License. It is funded through the [NGI0 Core](https://nlnet.nl/core) Fund, a fund established by NLnet with financial support from the European Commission's [Next Generation Internet](https://ngi.eu)  programme, under the aegis of  [DG Communications Networks, Content and Technology](https://commission.europa.eu/about-european-commission/departments-and-executive-agencies/communications-networks-content-and-technology_en) under grant agreement No [101092990](https://cordis.europa.eu/project/id/101092990).
