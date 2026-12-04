# RISC-V D-Cache UVM Verification

UVM verification of the data cache used in the
[SwitchMCU](https://github.com/Rice-MECE-Capstone-Projects/SwitchMCU) RISC-V processor.
The cache RTL is inherited from previous semesters of SwitchMCU and is not
included in this repository; this project builds the verification environment around it.

The cache is a 2 KB, direct-mapped, write-through, no-write-allocate data cache with 32-byte
lines. A memory bridge refills a line from word-addressed memory on a read miss.

<img src="assets/structure.png" width="600" alt="UVM testbench architecture">

The testbench includes:

- a UVM agent (sequencer, driver, monitor) that acts as the CPU;
- a scoreboard with a reference model that checks every access;
- constrained-random and directed tests;
- SystemVerilog assertions on the CPU and memory interfaces (`cache_sva.sv`);
- functional coverage of hits, misses, word offsets, cache sets and tags.

## Running

Requires QuestaSim with UVM. First copy the cache RTL from SwitchMCU into a `dut/` folder:
`cache.v`, `data_cache_interface.v`, `dataMem.v` and the memory image `memory_dump.hex`. Then run
from the repository root:

```shell
cp dut/memory_dump.hex .
vlib work
vlog -sv +cover=bcesft dut/cache.v dut/data_cache_interface.v dut/dataMem.v
vlog -sv top.sv
vsim -c -coverage work.top +UVM_TESTNAME=cpu_closure_test -do "run -all; quit -f"
```

Use `+UVM_TESTNAME=cpu_test` for the random test.
