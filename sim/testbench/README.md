## Setup

Simulation requires **QuestaSim** (ModelSim-compatible) to be installed and available on your `PATH` — make sure `vlib`, `vlog`, and `vsim` can be called from your terminal before proceeding.

If this is your first time running the project, create the QuestaSim working library before anything else:

```bash
vlib work
```

This only needs to be done once per environment. Run everything from `sim/testbench/`, where two executable scripts are provided:

- **`run`** — headless simulation. Compiles `src/hydra_pkg.sv`, `hydra_arbiter`, `hydra_scratchpad`, `hydra_transform` and `hydra_tb.sv` (the testbench drives the transform's MMR-side inputs directly, so `hydra_top` and `hydra_mmr` are not included) and runs the testbench without opening any GUI, then exits. All `$display` output is captured in `hydra_tb.log` and waveform data is dumped to `hydra_tb.vcd`. This is the quickest way to iterate: edit a source file, run `./run`, and check the log.

- **`runwave`** — GUI simulation. Compiles and opens QuestaSim's graphical interface with all signals already added to the Wave window and the simulation run in full. `$display` output appears in QuestaSim's Transcript panel and waveforms are interactive in the Wave panel. Use this when you need more in-depth visual inspection inside QuestaSim — it gives you access to memory cell contents and additional debugging tools such as FSM state visualization.

If you are using `run` and want to inspect the generated `.vcd` waveform file without leaving your editor, the [**Surfer**](https://marketplace.visualstudio.com/items?itemName=surfer-project.surfer) extension for VSCode renders `.vcd` files as interactive waveforms directly in the editor — just open `hydra_tb.vcd` after a run. If you are not using VSCode, [**GTKWave**](https://gtkwave.sourceforge.net/) is a free, platform-independent alternative that opens `.vcd` files directly.