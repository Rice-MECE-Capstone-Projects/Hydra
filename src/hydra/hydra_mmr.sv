//////////////////////////////////////////////////////////////////////////////////////////////////
// hydra_mmr.sv
//
// Author: Giovanni Sirtori <gs86@rice.edu>
//
// Description: Implements an AHB-Lite slave interface through 
// which the host CPU programs transfer descriptors and reads status.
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

// Register map:
// Offset CTRL      : [0]=START, [3:1]=MODE[2:0], [8:4]=SCALE_SHIFT[4:0], [9]=SIGNED_OUT, [10]=ROUND_EN, [12:11]=REDUCE_OP,
//                    [13]=POOL_2D (Mode E: k x k pooling over rows of COLS words)
// Offset SRC       : [ADDR_WIDTH-1:0]
// Offset DST       : [ADDR_WIDTH-1:0]
// Offset LEN       : [LEN_WIDTH-1:0]
// Offset STATUS    : [2]=BUSY, [1]=ERROR, [0]=DONE
// Offset COLS      : [LEN_WIDTH-1:0] Mode E 2D input row width W in words
//
// While BUSY, all writes are ignored so the in-flight descriptor cannot change.
// Accepting a new START clears DONE and ERROR.

import hydra_pkg::*;
module hydra_mmr (
    input logic clk,
    input logic rst_n,

    // Status input from hydra_transform
    input logic irq,
    input logic error,
    input logic busy,

    // AHB-Lite slave port
    input  logic [ADDR_WIDTH-1:0] HADDR,
    input  logic [DATA_WIDTH-1:0] HWDATA,
    input  logic                  HWRITE,
    input  logic [           1:0] HTRANS,
    input  logic                  HSEL,
    input  logic                  HREADY,
    output logic [DATA_WIDTH-1:0] HRDATA,
    output logic                  HREADYOUT,
    output logic                  HRESP,

    // Decoded control outputs to hydra_transform
    output logic                            start,
    output hydra_mode                       mode,
    output logic           [ DATA_BITS-1:0] scale_shift,
    output logic                            signed_out,
    output logic                            round_en,
    output hydra_reduce_op                  reduce_op,
    output logic                            pool_2d,
    output logic           [ LEN_WIDTH-1:0] pool_cols,
    output logic           [ADDR_WIDTH-1:0] src_addr,
    output logic           [ADDR_WIDTH-1:0] dst_addr,
    output logic           [ LEN_WIDTH-1:0] length
);
  // Field widths used to slice CTRL and to decode the register offset
  localparam int unsigned MODE_BITS       = $bits(hydra_mode);
  localparam int unsigned MMR_OFFSET_BITS = $bits(hydra_mmr_map);

  // Sticky STATUS bits, and the address-phase info of a write held for its data phase
  logic error_reg, irq_reg;
  logic phase_valid_r, phase_valid_w;
  hydra_mmr_map mmr_offset_r, mmr_offset_w;

  // A read is a valid (NONSEQ/SEQ) transfer to the MMR with HWRITE low
  assign phase_valid_r = HTRANS[1] && HSEL && !HWRITE;
  assign mmr_offset_r  = hydra_mmr_map'(HADDR[MMR_OFFSET_BITS-1:0]);

  // MMR has no wait states and never signals errors
  assign HREADYOUT     = 1;
  assign HRESP         = 0;

  // Read path: combinational, so data is ready in the same cycle as the address phase
  // (hydra_top registers it into the data phase)
  always_comb begin
    if (phase_valid_r && HREADY) begin
      case (mmr_offset_r)
        CTRL:
        // CTRL reads back the fields in their register positions (START reads as the current pulse)
        HRDATA = {
          (DATA_WIDTH - MODE_BITS - DATA_BITS - 6)'(0),
          pool_2d,
          reduce_op,
          round_en,
          signed_out,
          scale_shift,
          mode,
          start
        };
        SRC: HRDATA = src_addr;
        DST: HRDATA = dst_addr;
        LEN: HRDATA = length;
        // STATUS = {BUSY, ERROR, DONE}; BUSY is live from hydra_transform, the others are sticky
        STATUS: HRDATA = {(DATA_WIDTH - 3)'(0), busy, error_reg, irq_reg};
        COLS: HRDATA = pool_cols;

        default: HRDATA = '0;
      endcase

      // Simulation trace of every MMR read
      $display(" [HYDRA]: Reading: %0h from MMR offset: %0h", HRDATA, mmr_offset_r);
    end
  end

  // Write path and status: AHB writes carry data one cycle after the address, so the address
  // phase is captured here and the register is updated in the following (data) phase
  always_ff @(posedge clk) begin
    // Reset: no transfer, every register cleared
    if (!rst_n) begin
      phase_valid_w <= 0;
      mmr_offset_w  <= hydra_mmr_map'('0);
      start         <= 0;
      mode          <= IDLE;
      scale_shift   <= '0;
      signed_out    <= 0;
      round_en      <= 0;
      reduce_op     <= POOL_SUM;
      pool_2d       <= 0;
      pool_cols     <= '0;
      src_addr      <= '0;
      dst_addr      <= '0;
      length        <= '0;
      error_reg     <= 0;
      irq_reg       <= 0;
    end else begin
      // `top` sends interrupt on irq_hydra = (done || error), so CPU needs to read
      // STATUS to understand whether HYDRA was successfull or not
      error_reg     <= error ? 1 : error_reg;
      irq_reg       <= irq ? 1 : irq_reg;
      start         <= 0;  // single-cycle pulse

      // Capture the address phase of a write (valid transfer, selected, bus not stalled)
      phase_valid_w <= HTRANS[1] && HSEL && HWRITE && HREADY;  // only write during Data Phase
      mmr_offset_w  <= (HTRANS[1] && HSEL && HREADY) ? mmr_offset_r : mmr_offset_w;
      // Reads are combinational (above), so a write's data phase is never blocked
      // by a read address phase that overlaps it
      // Data phase of a captured write. Ignored while BUSY so the running descriptor stays fixed
      if (phase_valid_w && HREADY && !busy) begin
        $display(" [HYDRA]: Writing to MMR offset: %0h with data: %0h", mmr_offset_w, HWDATA);
        case (mmr_offset_w)
          CTRL: begin
            // Clear-on-start: a new transfer begins with fresh status
            if (HWDATA[0]) {error_reg, irq_reg} <= '0;
            // Decode the CTRL fields (bit positions are listed at the top of this file)
            start       <= HWDATA[0];
            mode        <= hydra_mode'(HWDATA[MODE_BITS:1]);
            scale_shift <= HWDATA[DATA_BITS+MODE_BITS:MODE_BITS+1];
            signed_out  <= HWDATA[DATA_BITS+MODE_BITS+1];
            round_en    <= HWDATA[DATA_BITS+MODE_BITS+2];
            reduce_op   <= hydra_reduce_op'(HWDATA[DATA_BITS+MODE_BITS+4:DATA_BITS+MODE_BITS+3]);
            pool_2d     <= HWDATA[DATA_BITS+MODE_BITS+5];
          end
          // Source address in RAM and destination address in the scratchpad (both bus addresses)
          SRC:    src_addr <= HWDATA[ADDR_WIDTH-1:0];
          DST:    dst_addr <= HWDATA[ADDR_WIDTH-1:0];
          // Saturate instead of truncating, so an oversized LEN fails the bounds check
          LEN:    length <= (|HWDATA[DATA_WIDTH-1:LEN_WIDTH]) ? '1 : HWDATA[LEN_WIDTH-1:0];
          // Any write to STATUS clears DONE and ERROR
          STATUS: {error_reg, irq_reg} <= '0;
          // Saturate like LEN, so an oversized width fails the 2D width check
          COLS:   pool_cols <= (|HWDATA[DATA_WIDTH-1:LEN_WIDTH]) ? '1 : HWDATA[LEN_WIDTH-1:0];
        endcase
      // Trace writes dropped because a transfer is running
      end else if (phase_valid_w && HREADY && busy) begin
        $display(" [HYDRA]: Ignored write to MMR offset: %0h while busy", mmr_offset_w);
      end
    end
  end

endmodule
