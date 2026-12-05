## Architectural decisions:
1. **Scratchpad access:** Single-port SRAM. HYDRA writes through a private sideband port and always wins the port; a CPU read over AHB that collides with a HYDRA write is held (HREADYOUT low) and then returns the post-write data. Software should read results only after STATUS.DONE.
2. **AHB burst length:** INCR16. One burst per row of the 8x16 block. Arbiter preempts at burst boundaries only — HYDRA completes the current 16-beat burst before yielding grant.
3. **Error handling:** Abort immediately on HRESP = ERROR, or on a START whose descriptor is invalid (LEN zero or not a whole number of blocks/windows, output past the end of the scratchpad, bad COLS in Mode E 2D). FSM transitions to an ERROR halt state, STATUS.ERROR set in MMR. Transfer must be restarted by the CPU.
4. **Transposition flow:** Fill phase writes row-major into the ping-pong buffer (beat counter = buffer column index). Drain phase reads the buffer back in the same row-major order and writes each word to its transposed scratchpad address (row r, column c of a block goes to word c·8 + r) through the private sideband port. The drain starts while the first block is still filling, and the last block is finished in a FLUSH state after the reads end.
5. **Reduction flow:** Mode E consumes a source stream and writes one flat, sequential output per reduction window. It has no flush phase, unlike Mode B, and uses the streaming shape of Mode C. In 2D mode the image streams row by row, so one partial result is kept per window of the current band of k rows (`pool_line`, up to `MAX_POOL_COLS` = 64 windows per row).
6. **Compile-time Mode E parameters:** the window size k (`+define+HYDRA_POOL_SIZE=<k>`, power of two, default 4) and the widest 2D row (`+define+HYDRA_MAX_POOL_COLS=<n>` windows, default 64) are fixed when the RTL is built. The benchmark Makefiles pass `HYDRA_POOL_SIZE` to `wsim` from their `P=` variable.
7. **Busy lockout:** MMR writes are ignored while STATUS.BUSY is set, so a running descriptor cannot change. Accepting a new START clears DONE and ERROR.

---

## Scratchpad interface
### Sideband port signals (driven by `hydra_transform`):
```SystemVerilog
    output logic                  SCRATCH_WE,
    output logic [ADDR_WIDTH-1:0] SCRATCH_WADDR,   // byte offset from HYDRA_SCRATCH_BASE
    output logic [DATA_WIDTH-1:0] SCRATCH_WDATA
```

### Parameters defined in `config/rv32gc/config.vh` (via `patch/config_rv32gc.patch`)
```SystemVerilog
// HYDRA DMA engine
localparam logic HYDRA_SUPPORTED            = 1;
localparam logic [63:0] HYDRA_BASE          = 64'h2000_0000;   // whole HYDRA slave region
localparam logic [63:0] HYDRA_RANGE         = 64'h0001_FFFF;
localparam logic [63:0] HYDRA_MMR_BASE      = 64'h2000_0000;
localparam logic [63:0] HYDRA_MMR_RANGE     = 64'h0000_0FFF;
localparam logic [63:0] HYDRA_SCRATCH_BASE  = 64'h2001_0000;
localparam logic [63:0] HYDRA_SCRATCH_RANGE = 64'h0000_7FFF;
localparam PLIC_HYDRA_ID = 32'd8;
```

See the [top-level README](../README.md#register-map-offsets-from-0x2000_0000) for the MMR register map.
