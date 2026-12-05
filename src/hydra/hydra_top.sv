//////////////////////////////////////////////////////////////////////////////////////////////////
// hydra_top.sv
//
// Author: Giovanni Sirtori <gs86@rice.edu>
//
// Description: Top-level integration module. Instantiates the
// arbiter, MMR register file, scratchpad memory, and transform
// datapath. Connects to the Wally AHB-Lite bus fabric as a second
// master alongside the CPU.
//
// A component of the HYDRA project.
// https://github.com/Rice-MECE-Capstone-Projects/Hydra
//
// Copyright (C) 2025-26 Rice University
//
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
//
// Licensed under the Solderpad Hardware License v 2.1 (the “License”); you may not use this file
// except in compliance with the License, or, at your option, the Apache License version 2.0. You
// may obtain a copy of the License at
//
// https://solderpad.org/licenses/SHL-2.1/
//
// Unless required by applicable law or agreed to in writing, any work distributed under the
// License is distributed on an “AS IS” BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND,
// either express or implied. See the License for the specific language governing permissions
// and limitations under the License.
//////////////////////////////////////////////////////////////////////////////////////////////////

import hydra_pkg::*;
module hydra_top #(
    // Address windows of HYDRA's two slave regions; must match HYDRA_* in Wally's config.vh
    parameter MMR_BASE      = 'h2000_0000,
    parameter MMR_RANGE     = 'h0000_0FFF,
    parameter SCRATCH_BASE  = 'h2001_0000,
    parameter SCRATCH_RANGE = 'h0000_7FFF
) (
    input logic clk,
    input logic rst_n,

    // AHB-Lite slave port (CPU programs MMR / reads scratchpad)
    input  logic                  hydra_HSEL,   // from uncore adrdecs
    input  logic [ADDR_WIDTH-1:0] HADDR_s,
    input  logic [DATA_WIDTH-1:0] HWDATA_s,
    input  logic                  HWRITE_s,
    input  logic [           1:0] HTRANS_s,
    input  logic                  HREADY_s,
    output logic [DATA_WIDTH-1:0] HRDATA_s,
    output logic                  HREADYOUT_s,
    output logic                  HRESP_s,

    // AHB-Lite master port (HYDRA reads from RAM)
    output logic [  ADDR_WIDTH-1:0] HADDR_m,
    output logic [             2:0] HBURST_m,
    output logic [             2:0] HSIZE_m,
    output logic [             1:0] HTRANS_m,
    output logic [  DATA_WIDTH-1:0] HWDATA_m,
    output logic [DATA_WIDTH/8-1:0] HWSTRB_m,
    output logic                    HWRITE_m,
    output logic [             3:0] HPROT_m,
    output logic                    HMASTLOCK_m,
    input  logic [  DATA_WIDTH-1:0] HRDATA_m,
    input  logic                    HREADY_m,
    input  logic                    HRESP_m,

    // Arbitration handshake with wallypipelinedsoc
    input  logic HTRANS1_cpu,  // CPU's HTRANS[1] for arbitration
    output logic hydra_grant,  // 1 = HYDRA owns the bus

    // Interrupt
    output logic irq_hydra
);

  // MMR signals
  // MMR signals: slave-side responses, plus the decoded descriptor driven to hydra_transform
  logic                             HSEL_mmr;
  logic           [ DATA_WIDTH-1:0] HRDATA_mmr;
  logic                             HRESP_mmr;
  logic                             HREADYOUT_mmr;
  // Decoded CTRL fields
  logic                             mmr_start;
  hydra_mode                        mmr_mode;
  logic           [  DATA_BITS-1:0] mmr_scale_shift;
  logic                             mmr_signed_out;
  logic                             mmr_round_en;
  hydra_reduce_op                   mmr_reduce_op;
  logic                             mmr_pool_2d;
  logic           [  LEN_WIDTH-1:0] mmr_pool_cols;
  // Descriptor registers (SRC, DST, LEN)
  logic           [ ADDR_WIDTH-1:0] mmr_src_addr;
  logic           [ ADDR_WIDTH-1:0] mmr_dst_addr;
  logic           [  LEN_WIDTH-1:0] mmr_length;

  // Scratchpad sideband port signals
  logic                             HSEL_scratch;
  logic           [ DATA_WIDTH-1:0] HRDATA_scratch;
  logic                             HRESP_scratch;
  logic                             HREADYOUT_scratch;
  // Private write port from hydra_transform into the scratchpad
  logic                             SCRATCH_WE;
  logic           [ ADDR_WIDTH-1:0] SCRATCH_WADDR;
  logic           [ DATA_WIDTH-1:0] SCRATCH_WDATA;

  // Internal signals
  // HSEL_none: the access hits neither region; HADDR_in: the address relative to its region
  logic                             HSEL_none;
  logic           [ ADDR_WIDTH-1:0] HADDR_in;
  // DST as a scratchpad byte offset, and the transform's status back to the MMR and arbiter
  logic           [ ADDR_WIDTH-1:0] hydra_dst_addr;
  logic           [BEATS_WIDTH-1:0] hydra_currBeat;
  logic                             hydra_done;
  logic                             hydra_error;
  logic                             hydra_busy;
  logic                             hydra_HBUSREQ;
  logic                             HSEL_scratch_d, HSEL_scratch_next;

  // Constant master-port attributes: HYDRA only reads whole words, never locks the bus
  assign HPROT_m = 4'b0011;  // privileged, data, non-cacheable, non-bufferable
  assign HMASTLOCK_m = 0;
  assign HWSTRB_m = '1;  // word write
  // Region decode: an address is in a region when every bit outside RANGE matches BASE.
  // The MMR wins if the windows ever overlap
  assign HSEL_mmr = hydra_HSEL && &((MMR_BASE[ADDR_WIDTH-1:0] ~^ HADDR_s) | MMR_RANGE[ADDR_WIDTH-1:0]);
  assign HSEL_scratch = !HSEL_mmr && hydra_HSEL && &((SCRATCH_BASE[ADDR_WIDTH-1:0] ~^ HADDR_s) | SCRATCH_RANGE[ADDR_WIDTH-1:0]);
  assign HSEL_none = !(HSEL_mmr || HSEL_scratch);
  // Rebase the slave address so the MMR and scratchpad both see offsets from 0
  assign HADDR_in = HSEL_mmr ? (HADDR_s - MMR_BASE[ADDR_WIDTH-1:0]) :
                               (HSEL_scratch ? (HADDR_s - SCRATCH_BASE[ADDR_WIDTH-1:0]) : HADDR_s);
  // Software programs DST as a bus address; the transform writes scratchpad offsets
  assign hydra_dst_addr = mmr_dst_addr - SCRATCH_BASE[ADDR_WIDTH-1:0];
  // PLIC interrupt on completion or error; software reads STATUS to tell them apart
  assign irq_hydra = hydra_done || hydra_error;

  // While the scratchpad stalls a read (HREADY_s low), HADDR_s already holds the
  // next transfer, so keep the scratchpad selected until the stalled read completes
  assign HSEL_scratch_next = HREADY_s ? HSEL_scratch : HSEL_scratch_d;

  // Slave response mux, registered so responses land in the AHB data phase
  always_ff @(posedge clk) begin
    HSEL_scratch_d <= rst_n && HSEL_scratch_next;

    // Read data from the selected region (zero when the MMR is not selected)
    HRDATA_s <= HSEL_scratch_next ? HRDATA_scratch : ({DATA_WIDTH{HSEL_mmr}} & HRDATA_mmr);

    // MMR is zero-wait-state; the scratchpad stalls reads that collide with HYDRA writes
    // HSEL_none ensures HREADYOUT_s=1 during idle cycles to prevent bus lockup
    HREADYOUT_s <= HSEL_scratch_next ? HREADYOUT_scratch : ((HSEL_mmr && HREADYOUT_mmr) || HSEL_none);
    HRESP_s <= HSEL_scratch_next ? HRESP_scratch : (HSEL_mmr && HRESP_mmr);
  end

  // Bus arbiter: decides when HYDRA may drive the shared AHB (CPU has priority between bursts)
  hydra_arbiter arbiter (
      .clk,  // all submodules share HYDRA's clock and active-low reset
      .rst_n,
      .hydra_HBUSREQ,
      .hydra_currBeat,
      .cpu_HBUSREQ(HTRANS1_cpu),

      .hydra_grant
  );

  // Memory-mapped registers: CPU writes the descriptor here and polls STATUS
  hydra_mmr mmr (
      .clk,
      .rst_n,
      .irq(irq_hydra),
      .error(hydra_error),
      .busy(hydra_busy),
      .HADDR(HADDR_in),
      .HWDATA(HWDATA_s),
      .HWRITE(HWRITE_s),
      .HTRANS(HTRANS_s),
      .HSEL(HSEL_mmr),
      .HREADY(HREADY_s),

      // Outputs: slave responses, then the decoded descriptor
      .HRDATA     (HRDATA_mmr),
      .HREADYOUT  (HREADYOUT_mmr),
      .HRESP      (HRESP_mmr),
      .start      (mmr_start),  // one-cycle pulse when CTRL.START is written
      .mode       (mmr_mode),
      .scale_shift(mmr_scale_shift),  // Mode C quantization settings
      .signed_out (mmr_signed_out),
      .round_en   (mmr_round_en),
      .reduce_op  (mmr_reduce_op),  // Mode E reduction settings
      .pool_2d    (mmr_pool_2d),
      .pool_cols  (mmr_pool_cols),
      .src_addr   (mmr_src_addr),  // transfer descriptor
      .dst_addr   (mmr_dst_addr),
      .length     (mmr_length)
  );

  // 32 KB output buffer: CPU reads over AHB, HYDRA writes through the sideband port
  hydra_scratchpad scratchpad (
      .clk,
      .rst_n,
      .HSEL  (HSEL_scratch),
      .HADDR (HADDR_in),
      .HTRANS(HTRANS_s),
      .HWRITE(HWRITE_s),
      .HREADY(HREADY_s),
      .SCRATCH_WE,
      .SCRATCH_WADDR,
      .SCRATCH_WDATA,

      // Outputs: CPU read data and handshake
      .HRDATA   (HRDATA_scratch),
      .HRESP    (HRESP_scratch),
      .HREADYOUT(HREADYOUT_scratch)
  );

  // Datapath and AHB master FSM: reads the source from RAM, transforms it, writes the scratchpad
  hydra_transform u_transform (
      .clk,
      .rst_n,
      .scale_shift(mmr_scale_shift),
      .signed_out (mmr_signed_out),
      .round_en   (mmr_round_en),
      .reduce_op  (mmr_reduce_op),
      .pool_2d    (mmr_pool_2d),
      .pool_cols  (mmr_pool_cols),
      // Descriptor from the MMR
      .start      (mmr_start),
      .mode       (mmr_mode),
      .src_addr   (mmr_src_addr),
      .dst_addr   (hydra_dst_addr),
      .length     (mmr_length),
      // The master only sees HREADY while it holds the grant, so it stalls whenever the CPU owns the bus
      .HREADY     (HREADY_m && hydra_grant),
      .HRDATA     (HRDATA_m),
      .HRESP      (HRESP_m),

      // Outputs: bus request to the arbiter, AHB master signals
      .HBUSREQ (hydra_HBUSREQ),
      .HADDR   (HADDR_m),
      .HBURST  (HBURST_m),
      .HSIZE   (HSIZE_m),
      .HTRANS  (HTRANS_m),
      .HWDATA  (HWDATA_m),
      .HWRITE  (HWRITE_m),
      // Sideband writes to the scratchpad, then status
      .SCRATCH_WE,
      .SCRATCH_WADDR,
      .SCRATCH_WDATA,
      .currBeat(hydra_currBeat),
      .done    (hydra_done),
      .error   (hydra_error),
      .busy    (hydra_busy)
  );

endmodule
