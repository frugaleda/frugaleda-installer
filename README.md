# FrugalEDA installer

Installers of the **FrugalEDA** suite: LibrePCB + SuperLibre library, JOINUS-D, L2SPICE, FrugalPlot, JSIM/JoSIM simulators and SPICE examples, for 7 platforms.

| Platform | Installer file | Type |
|---|---|---|
| macOS Apple Silicon | `frugaleda-installer-v<version>-macos-arm64.zip` | graphical (Qt Installer Framework) |
| macOS Intel | `frugaleda-installer-v<version>-macos-x64.zip` | graphical |
| Windows 64-bit | `frugaleda-installer-v<version>-windows-x64.exe` | graphical |
| Ubuntu 24.04 x64 | `frugaleda-installer-v<version>-ubuntu2404-x64.run` | graphical |
| CentOS Stream 9 x64 | `frugaleda-installer-v<version>-centos9-x64.run` | graphical |
| Ubuntu 24.04 arm64 | `frugaleda-installer-v<version>-ubuntu2404-arm64.run` | terminal (shell installer) |
| CentOS Stream 9 arm64 | `frugaleda-installer-v<version>-centos9-arm64.run` | terminal (shell installer) |

Download the installers and their SHA-256 checksums from the **Releases** page of this project.

---

## Installation manual

### What gets installed

| Component | Content |
|---|---|
| Core (always) | `FrugalEDA.ini`, *Getting started* guide (`README.html`, `README.md`), installer licence (`LICENSE.txt`, `NOTICE.txt`), links to the workspaces |
| LibrePCB | PCB/layout editor (upstream build; on Linux arm64 built by FrugalEDA) |
| SuperLibre | superconducting-electronics library for LibrePCB |
| JOINUS-D | JOINUS-D application |
| L2SPICE | L2SPICE application |
| FrugalPlot | FrugalPlot application |
| Simulators | JSIM and JoSIM command-line simulators |
| Examples | LibrePCB schematics of superconducting digital circuits with tutorial |

Each component keeps its own licence, shown (and to be accepted) during installation.

Installation folder: `/Applications/FrugalEDA` (macOS), `C:\Program Files\FrugalEDA` (Windows), `~/FrugalEDA` (Linux, no administrator rights needed).

### macOS

1. Unzip the downloaded `.zip` and open `FrugalEDA-Installer.app`.
2. If macOS refuses to open it (application from an unidentified developer), open **System Settings → Privacy & Security** and click **Open Anyway**, then confirm.
3. Follow the wizard: installation folder, components, licences.

### Windows

1. Run the `.exe`. If Windows SmartScreen shows *Windows protected your PC*, click **More info → Run anyway**.
2. Accept the administrator prompt (installation in `C:\Program Files`).
3. Follow the wizard. Start-menu shortcuts are created in **FrugalEDA**.

### Linux x64 (Ubuntu 24.04, CentOS Stream 9)

```bash
chmod +x frugaleda-installer-v<version>-<platform>.run
./frugaleda-installer-v<version>-<platform>.run
```

The graphical wizard installs into `~/FrugalEDA` and adds the applications to the desktop menu.

### Linux arm64 (Ubuntu 24.04, CentOS Stream 9)

```bash
chmod +x frugaleda-installer-v<version>-<platform>.run
./frugaleda-installer-v<version>-<platform>.run
```

The installer runs in the terminal and asks for the installation folder, the components and the acceptance of the licences. Options go after `--`:

| Option | Effect |
|---|---|
| `--prefix DIR` | installation folder (default `~/FrugalEDA`) |
| `--without C1,C2` | do not install these components |
| `--only C1,C2` | install only these components (plus their dependencies) |
| `--yes --accept-licenses` | unattended installation (both options are required) |
| `--list` | list the components and exit |
| `--help` | show the help |

Example: `./frugaleda-installer-v<version>-ubuntu2404-arm64.run -- --prefix ~/apps/FrugalEDA --without examples`

The installer first unpacks itself into `$TMPDIR` (default `/tmp`). If that filesystem is too small: `TMPDIR=~/tmp ./frugaleda-installer-….run`.

At the end, it checks the system libraries the applications need and prints the missing ones with the package to install.

### Linux system requirements

A desktop installation (Ubuntu Desktop, CentOS Stream Workstation) already has everything. On a minimal system, install:

```bash
sudo apt install libgl1 libegl1 libopengl0 libglx0 libx11-6 libx11-xcb1 libxcb1 libfontconfig1 libfreetype6 libharfbuzz0b libdbus-1-3 libxkbcommon0 libxkbcommon-x11-0
```

```bash
sudo dnf install mesa-libGL mesa-libEGL libglvnd-opengl libX11 libX11-xcb libxcb libSM libICE fontconfig freetype harfbuzz dbus-libs libxkbcommon libxkbcommon-x11 dejavu-sans-fonts
```

### After installation

* **LibrePCB workspace**: the installer uses your existing LibrePCB workspace (from `LibrePCB.ini`), or creates `~/LibrePCB-Workspace` when there is none. The SuperLibre library is installed into `<workspace>/data/libraries/local/`; a reference copy stays in `FrugalEDA/library/`.
* **`FrugalEDA.ini`** (`~/.config/FrugalEDA/` on macOS/Linux, `%APPDATA%\FrugalEDA\` on Windows) gives the installation folder and the simulator paths to L2SPICE and JOINUS-D.
* The **L2SPICE and JOINUS-D workspaces** are created by the applications on their first launch.

### Uninstall and update

* macOS, Windows, Linux x64: run `FrugalEDA-MaintenanceTool` in the installation folder.
* Linux arm64: run `<installation folder>/uninstall.sh`.
* All workspaces (LibrePCB, JOINUS-D, L2SPICE), including the SuperLibre copy in the LibrePCB workspace, are kept.
* To update, uninstall the previous version, then install the new one. The Linux arm64 installer detects an existing installation and offers to uninstall it first.

---

## Building the installer

Every component is fetched from its **GitLab release** (generic package registry); nothing is stored in this repository except the examples (`examples/*.zip`). The version of each component is pinned in [`ci/components.yml`](ci/components.yml); the installer's own version is `<Version>` in [`config/config.xml`](config/config.xml).

### Locally

Prerequisites: the [Qt Installer Framework](https://doc.qt.io/qtinstallerframework/) (`binarycreator` in `PATH`), `curl`, `tar`/`unzip`. macOS additionally uses the built-in `hdiutil`/`ditto`. 

Note for components to install that are in private projects: set a GitLab personal access token with the `read_api` scope.

```bash
GITLAB_TOKEN=glpat-… ./build-installer.sh
```

produces `dist/frugaleda-installer-v<version>-<platform>.<zip|exe|run>` plus `checksums-<platform>.txt` and the bill of materials `bom-<platform>.txt`.

Useful variants:

```bash
L2SPICE_VERSION=v0.9.2 ./build-installer.sh            # override one pinned version
JOINUSD_LOCAL=/path/to/JOINUS-D.app ./build-installer.sh  # use a local build instead of a release
./build-installer.sh --exclude joinusd                  # leave a component out
./build-installer.sh --skip-stage                       # rebuild from the payload already staged (no download: versions are NOT refreshed)
```

`./build-installer.sh --help` lists all options.

After editing the *Getting started* guide (`readme/README.md`, `readme/readme.css` or the diagram SVG), rebuild and commit `readme/README.html` and the diagram PNG: `ci/scripts/build-readme-html.sh` (requires `pandoc` and `rsvg-convert`, not available on the CI runners). The same scripts (`ci/scripts/`) are used by the GitLab pipeline, so a local build reproduces a CI build.

### GitLab CI/CD

| Tag | Pipeline |
|---|---|
| `vX.Y.Z-<platform>` | builds (and on Linux arm64 tests) the installer of one platform and uploads it to the package registry |
| `vX.Y.Z-release` | builds the 7 installers, then creates the GitLab release (installers, checksums, component versions) |
| `vX.Y.Z-librepcb-arm64` | rebuilds and tests the LibrePCB linux-aarch64 bundle |

`X.Y.Z` must match `<Version>` in `config/config.xml`. A tag is a frozen pointer: after changing a CI file, delete and recreate the test tag on the new commit.

The Linux arm64 installers do not build LibrePCB: they download the linux-aarch64 bundle from this project's package registry (`librepcb-mirror/<LibrePCB version>/`). Each GitLab project has its own registry, so in a new project, or after changing `LIBREPCB_VERSION` in `ci/components.yml`, publish the bundle first:

1. Tag `vX.Y.Z-librepcb-arm64` on the release commit, push it, and wait for its pipeline to pass (about 3 h: build, then tests on Ubuntu 24.04 and CentOS Stream 9).
2. Tag `vX.Y.Z-release` on the same commit, then push it.

If a `-release` pipeline fails on the arm64 jobs because the bundle is missing (`download failed: …/librepcb-mirror/…-linux-aarch64.tar.gz`), run step 1, then retry the 2 failed jobs: the release job runs once they pass.

### Repository layout

| Path | Content |
|---|---|
| `ci/components.yml` | component versions, GitLab projects and registry names (single source of truth) |
| `ci/platforms/` | one CI job file per platform |
| `ci/mirror-librepcb.yml` | LibrePCB mirror and linux-aarch64 build/test jobs |
| `ci/scripts/` | `stage-payload.sh` (fetch + normalise into `packages/*/data`), `render-meta.sh`, `build-qtifw.sh`/`.ps1`, `build-shell-installer.sh`, tests, shared `lib.sh` |
| `config/` | QtIFW `config.xml` (installer version), `controller.qs` (wizard logic, LibrePCB workspace detection), style, logo and icons, `LOGO-LICENSE.txt` (see [Trademarks and logo](#trademarks-and-logo)) |
| `packages/<component>/meta/` | QtIFW component metadata templates (`package.xml.in`), install scripts, licences |
| `examples/` | one zip per example LibrePCB project (same archives as in L2SPICE and JOINUS-D, built and deployed from the FrugalEDA-examples project), extracted by `stage-payload.sh` |
| `readme/` | *Getting started* guide installed at the top of the FrugalEDA folder: `README.md` (source), `README.html` and the design-flow diagram (`assets/`), both built by `ci/scripts/build-readme-html.sh` |
| `shell-installer/` | Linux arm64 shell installer (`install.sh.in`, `uninstall.sh.in`, `lib.sh`) |

`packages/*/data/`, `packages/*/meta/package.xml`, the rendered `*.in` files, `.stage/`, `.tools/`, `build/`, `dist/` and `artifacts/` are generated and ignored by git.

## Changelog

### V1.0.0

**Components and platforms**

- Complete rework: the components are fetched from the GitLab releases of each project (LibrePCB from librepcb.org), with versions pinned in `ci/components.yml`
- 7 platforms: macOS arm64 and x64, Windows x64, Ubuntu 24.04 x64 and arm64, CentOS Stream 9 x64 and arm64
- New components: JOINUS-D, FrugalPlot, JSIM and JoSIM simulators, SPICE examples; QtGrace removed; Superconductors library renamed SuperLibre
- Components: JOINUS-D v3.1.2, L2SPICE v0.9.2, FrugalPlot v1.2.2, LibrePCB 2.1.1, SuperLibre v0.3

**Linux**

- Linux x64: QtIFW installers using the portable Linux builds of the applications (bundled with linuxdeploy)
- Linux arm64: LibrePCB built by FrugalEDA (CentOS Stream 9, with OpenCASCADE) and a terminal shell installer (makeself) with unattended mode, uninstall script and system-library check; installers tested in CI before upload
- Fixed the Linux `LibrePCB.ini` location (`~/.config/LibrePCB/`)

**Build and CI**

- GitLab CI/CD: one job per platform (`vX.Y.Z-<platform>` tags), release of the 7 installers with checksums and component versions (`vX.Y.Z-release` tag), LibrePCB mirror job
- Build scripts shared by CI and local builds (`build-installer.sh`, `ci/scripts/`)

**Installation and project**

- `FrugalEDA.ini` written for the applications (installation root, simulator paths)
- FrugalEDA logo: installer icon, window icon and wizard logo; name and logo are SEFIRA trademarks, excluded from Apache 2.0 (`NOTICE.txt`, `config/LOGO-LICENSE.txt`), shown during installation and installed in the FrugalEDA folder
- README with installation manual and changelog (`CHANGELOG.md` removed)
- *Getting started* guide installed in the FrugalEDA folder (`README.html`, `README.md`, design-flow diagram), linked from the last page of the installer
- Clearer introduction page of the installer
- Project licence changed from MIT to Apache 2.0
- Repository cleaned: v0.2 binaries, releases and QtGrace package moved out of the repository

### V0.2

- FrugalEDA binaries v0.2 available in `Release v0.2`
- Added Linux Ubuntu 24.04 installer
- Superconductors.lib updated to v0.2
- L2SPICE binary updated to v0.2
- README updated for the new repository structure
- LICENSE.txt updated with correct Copyright
- FrugalEDA binaries moved to `Release v0.1` of this repository
- New clearer repository structure, with v0.1 moved to branch `main-v0.1`
- Changelog added

### V0.1

- FrugalEDA installers base version

## Credits

The FrugalEDA installer is part of the open-source FrugalEDA suite for education and research, developed by the French [SEFIRA](https://sefira.org) Society. Several of its applications were born at the [University Savoie Mont Blanc](https://www.univ-smb.fr/en/).

Supported by [SEFIRA](https://sefira.org) through the [NGI0 Core](https://nlnet.nl/core/) Fund and the [NGI0 Commons Fund](https://nlnet.nl/commonsfund),  funds established by NLnet with financial support from the European Commission's [Next Generation Internet](https://ngi.eu/) programme, under the aegis of [DG Communications Networks, Content and Technology](https://commission.europa.eu/about-european-commission/departments-and-executive-agencies/communications-networks-content-and-technology_en/) under grant agreements No [101092990](https://cordis.europa.eu/project/id/101092990/)  and No [101135429](https://cordis.europa.eu/project/id/101135429). Additional funding is made available by the [Swiss State Secretariat for Education, Research and Innovation](https://www.sbfi.admin.ch/sbfi/en/home.html) (SERI).

The installer bundles or relies on the following third-party projects, each under its own licence:

- [LibrePCB](https://librepcb.org), schematic and PCB editor
- [JoSIM](https://github.com/JoeyDelp/JoSIM) and [JSIM](https://gitlab.com/frugaleda/JSIM), superconducting circuit simulators
- [Qt Installer Framework](https://doc.qt.io/qtinstallerframework/), graphical installers
- [makeself](https://makeself.io), Linux arm64 shell installer
- [linuxdeploy](https://github.com/linuxdeploy/linuxdeploy), portable Linux bundles

Developed with the assistance of Anthropic's Claude (Opus), which helped design the build chain, implement and debug the installers, and harden the CI/CD scripts across platforms, under human direction and review.

## License

The FrugalEDA installer project is released under the [Apache 2.0](LICENSE.txt) license (see also [NOTICE.txt](NOTICE.txt)). Each installed component keeps its own licence, shown during installation.

## Trademarks and logo

The FrugalEDA name and logo are trademarks of SEFIRA (© 2026 SEFIRA, all rights reserved). They are **not** covered by the Apache 2.0 license. The logo files (`config/logo.png`, `config/installer-window.png`, `config/installer.icns`, `config/installer.ico`) may only be used unmodified, to refer to the FrugalEDA project. Forks and derivative works must replace them with their own name and logo. See [config/LOGO-LICENSE.txt](config/LOGO-LICENSE.txt).
