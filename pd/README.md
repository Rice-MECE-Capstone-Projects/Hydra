# HYDRA Physical Design

Benchmarking for HYDRA promises impressive performance benefits, but these improvements are only practical if they do not impose an excessive cost for fabrication. Therefore, the physical design branch of HYDRA aims to implement the system as a modern ASIC, in order to identify the true cost of HYDRA's abilities.

The physical design workflow is built around [ASAP7, an open-source PDK that emulates a hypothetical 7nm node](https://asap.asu.edu/). Although this PDK does not offer tape-out, as it is not based around a physical fabrication process, it does offer access to a relatively recent process node, without the constraints of licensure or NDAs. The workflow uses the Cadence ecosystem; currently, only Genus is integrated.

## Synthesis Results

The following table shows a breakdown of PPA figures for synthesis at 100 MHz. Synthesis was completed using mostly default settings in Genus.

| Component | Power | Area |
| --- | --- | --- |
| Wally SoC + HYDRA | 417.94 mW | 102960 µm² |
| &emsp;&emsp;Core CPU | 389.62 mW | 83739 µm² |
| &emsp;&emsp;HYDRA | 26.37 mW | 17898 µm² |
| &emsp;&emsp;Uncore | 1.88 mW | 1261 µm² |

## Directory Overview

- `Hydra/pd/setup.csh` - Sets environment variables and tool aliases for running PD scripts on Rice's CLEAR servers
- `Hydra/pd/constraints.sdc` - Defines clock and port delays/loads, currently very basic and needs development
- `Hydra/pd/genus/mmmc.tcl` - Creates process corners from standard cell library .LIB files
- `Hydra/pd/genus/rtl_list.f` - Lists out all SystemVerilog files used for synthesis
- `Hydra/pd/genus/genus.tcl` - Main synthesis script
- `Hydra/pd/genus/clean` - Removes synthesis byproducts, e.g. logfiles
- `Hydra/pd/genus/wally_core_rpt/` - Directory containing synthesis reports for the baseline Wally CPU
- `Hydra/pd/genus/wally_soc_rpt/` - Directory containing synthesis reports for the baseline Wally SoC
- `Hydra/pd/genus/wally_hydra_rpt/` - Directory containing synthesis reports for the Wally SoC, with Hydra

## Getting Started

To get started with the workflow, first clone the repository onto Rice's CLEAR server and switch to the `pd` branch. (You could also install the repo onto a different machine, but CLEAR already has Genus, Innovus, and the ASAP7 PDK available, so it is highly recommended.) Make sure you're using the `bash` shell, then source `Hydra/pd/setup.bash` to set the necessary environment variables and aliases.

### Synthesis with Genus

`cd` into `Hydra/pd/genus/`, then use `genus -f genus.tcl` to run the synthesis script with Genus. Depending on the configuration, Genus will take a couple hours to complete, after which it will emit a number of files. `rpt/` contains several reports on power, timing, and area, `out/` contains synthesis products for use with other tools (e.g. Innovus), `fv/` contains more products for running formal verification with other tools, and `genus.log` contains Genus logging output.

## Future Development

While the work here is technically sufficient to proceed into layout with Innovus, additional development of the synthesis flow is highly recommended first. The most glaring issue is the lack of a well-defined `constraints.sdc` file; the current version only defines a basic clock, and defaults all ports to the same delay and load. In reality, these parameters should be set according to each port's function, most notably those relating to the main AHB interface and its specific requirements.

Another area of work is with regards to power optimization. Currently, no effort is made to reduce power consumption, beyond that which is enabled by default in Genus. If future development wishes to pursue a low-power solution, i.e. tailoring the project for an embedded environment, there is ample room for adjustments in RTL and Genus scripts to improve the power consumption of the system.

An important note during development: Educational licenses for physical design tools (e.g. Genus, Innovus) often place limits on minimum feature size. To get around this constraint, the ASAP7 PDK includes 4x-scaled versions of its cells. These cells only differ in size, being scaled up by a factor of 4 in both width and height (i.e. 16x the area); the performance of the cells is the same regardless of scaling. The synthesis results at the top of this README accounts for this scaling factor.

With regards to version control, it's recommended to keep `pd` as a distinct branch of HYDRA, in order to isolate potentially disruptive RTL changes from other teams. Every so often, merge updates from `main` to stay up-to-date with the RTL team's changes. Also, avoid uploading heavy netlists and logfiles to the repo - the generated reports contain most of the relevant information regarding synthesis, and are much smaller in terms of disk space.
