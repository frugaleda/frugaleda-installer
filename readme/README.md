# Getting started with FrugalEDA

FrugalEDA is installed. This folder contains the whole suite for designing and simulating superconducting electronic circuits. This page tells you where everything is and how to run your first simulation.

Full documentation: <https://frugaleda.gitlab.io>

---

## 1. The design flow

![FrugalEDA design flow](assets/frugaleda-design-flow.png)

| Application | Use it to |
|---|---|
| **LibrePCB** | draw the schematic, using the **SuperLibre** components (junctions, sources, passives, simulation commands) |
| **JOINUS-D** | convert the schematic to a SPICE netlist, simulate it, and analyse digital circuits (margins, yield, optimisation); edits in the netlist can be back-annotated to the schematic |
| **L2SPICE** | the lightweight alternative: convert and back-annotate, simulate and plot, to check a schematic quickly |
| **FrugalPlot** | open and plot any result file (`.csv`, `.dat`, `.txt`) |
| **JSIM**, **JoSIM** | the simulators, run for you by JOINUS-D and L2SPICE (they can also be used from the command line) |

**JOINUS-D or L2SPICE?** Start with L2SPICE to learn the flow; move to JOINUS-D for digital circuit design and analysis.

---

## 2. What is in this folder

| Item | Content |
|---|---|
| `LibrePCB/`, `JOINUS-D/`, `L2SPICE/`, `FrugalPlot/` | the applications |
| `simulators/JSIM/`, `simulators/JoSIM/` | the simulators, with their manuals and licences |
| `library/` | a reference copy of the SuperLibre library (the working copy is in your LibrePCB workspace) |
| `Examples/` | example circuits |
| `README.html`, `README.md`, `assets/` | this guide |
| `LICENSE.txt`, `NOTICE.txt` | licence of the FrugalEDA installer; the FrugalEDA name and logo are SEFIRA trademarks |
| `LibrePCB-Workspace` | link to your LibrePCB workspace (your schematics and the SuperLibre library) |
| `JOINUS-Workspace` | link to the JOINUS-D workspace (netlists, simulation results) |
| `L2Spice-Workspace` | link to the L2SPICE workspace (netlists, simulation results) |
| `Licenses/` | licences of the installed components |
| `FrugalEDA-MaintenanceTool` | update or uninstall FrugalEDA (on Linux arm64: `uninstall.sh`) |
| `InstallationLog.txt`, `components.xml`, `network.xml`, `installerResources/`, `FrugalEDA-MaintenanceTool.dat/.ini` | used by the maintenance tool: do not modify or delete |

The `JOINUS-Workspace` and `L2Spice-Workspace` links work once the application has been started at least once (the workspace is created on the first launch).

---

## 3. Starting the applications

| System | Where |
|---|---|
| macOS | open the `.app` in each application folder, e.g. `JOINUS-D/JOINUS-D.app` (drag it to the Dock for quick access) |
| Windows | Start menu → **FrugalEDA** |
| Linux | your desktop's applications menu (FrugalEDA entries), or `JOINUS-D/JOINUS-D.sh`, `L2SPICE/L2SPICE.sh`, `FrugalPlot/FrugalPlot.sh`, `LibrePCB/bin/librepcb` |

> **macOS:** if an application is refused at first launch, open **System Settings → Privacy & Security** and click **Open Anyway**.

---

## 4. Your first simulation

The steps below use JOINUS-D; L2SPICE works the same way. Shortcuts are given for Windows and Linux: on macOS, use **Cmd** instead of **Ctrl**.

1. **Start JOINUS-D.** It opens on the Welcome screen.
2. **Create a project**: *File ▸ New JOINUS Project…* (`Ctrl+N`) and enter a name. The project folder is created in `JOINUS-Workspace/projects/`. You can skip this step: the next one offers to create a project for you.
3. **Create a schematic**: *New Schematic…* (`Ctrl+Shift+N`). JOINUS-D creates an empty LibrePCB project and opens it in **LibrePCB**.
4. **Draw the schematic** in LibrePCB with the components of the **Superconductors** library (SuperLibre): sources, Josephson junctions, passives, and a simulation command such as a transient analysis. Save it.
5. **Back in JOINUS-D**, convert the schematic to a SPICE netlist, choose the simulator (**JoSIM** or **JSIM**) and run the simulation. The results are plotted immediately and saved in `JOINUS-Workspace`; you can reopen them later in **FrugalPlot**.

To work on an existing design instead, use *Open Schematic…* (`Ctrl+Shift+O`) or *Open SPICE Netlist…* (`Ctrl+Alt+O`): files outside the workspace are copied in, and the originals are never modified.

Step-by-step guide: [JOINUS-D manual](https://frugaleda.gitlab.io/stable/documentation/joinus-d/joinus-d-manual.html), §4.

---

## 5. Using the simulators from the command line

JOINUS-D and L2SPICE run the simulators for you. To run them directly on a SPICE netlist:

```bash
<FrugalEDA>/simulators/JoSIM/josim-cli  circuit.cir
<FrugalEDA>/simulators/JSIM/jsim_n      circuit.cir
```

(`josim-cli.exe` and `jsim_n.exe` on Windows.) See the `README` and manual in each simulator folder for the options.

---

## 6. Where FrugalEDA stores its settings

| File / folder | Content |
|---|---|
| `FrugalEDA.ini` — `~/.config/FrugalEDA/` (macOS, Linux), `%APPDATA%\FrugalEDA\` (Windows) | installation folder and simulator paths, read by JOINUS-D and L2SPICE. Written by the installer: do not edit by hand |
| LibrePCB workspace | your schematics; SuperLibre in `data/libraries/local/Superconductors.lplib` |
| `~/JOINUS-Workspace`, `~/L2Spice-Workspace` | netlists and simulation results of JOINUS-D and L2SPICE |

---

## 7. Updating and uninstalling

* Run `FrugalEDA-MaintenanceTool` in this folder (Linux arm64: `uninstall.sh`).
* To update, uninstall this version, then install the new one.
* **Your work is kept**: the LibrePCB, JOINUS-D and L2SPICE workspaces, including the SuperLibre library in the LibrePCB workspace, are never deleted. Everything **inside this folder** is deleted, so do not store your own files here.

---

## 8. Help and citation

* Documentation and tutorials: <https://frugaleda.gitlab.io>
* Source code and issue trackers: <https://gitlab.com/frugaleda>
* If you use FrugalEDA in your work, please cite:

  S. Razmkhah and P. Febvre, "JOINUS: A User-Friendly Open-Source Software to Simulate Digital Superconductor Circuits," *IEEE Transactions on Applied Superconductivity*, vol. 30, no. 5, pp. 1-7, Aug. 2020, Art. no. 1300807, doi: [10.1109/TASC.2020.2976600](https://doi.org/10.1109/TASC.2020.2976600).

---

FrugalEDA is an open-source suite developed by [SEFIRA](https://sefira.org) for education and research, funded through the [NGI0 Core](https://nlnet.nl/core) fund established by NLnet with financial support from the European Commission's [Next Generation Internet](https://ngi.eu) programme.
Each component keeps its own licence (see `Licenses/`). The FrugalEDA name and logo are trademarks of SEFIRA.

Copyright (C) 2025-2026 SEFIRA and the FrugalEDA developers.
