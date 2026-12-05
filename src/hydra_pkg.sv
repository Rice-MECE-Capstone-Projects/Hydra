//////////////////////////////////////////////////////////////////////////////////////////////////
// hydra_pkg.sv
//
// Author: Giovanni Sirtori <gs86@rice.edu>
//
// Description: HYDRA's package.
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

`timescale 1ns / 1ps
package hydra_pkg;
  // -------------------------AHB Typedefs-------------------------
  // HBURST encodings (AMBA AHB-Lite). HYDRA issues INCR16 bursts by default (BURST_TYPE)
  typedef enum logic [2:0] {
    SINGLE = 3'b000,
    INCR   = 3'b001,
    WRAP4  = 3'b010,
    INCR4  = 3'b011,
    WRAP8  = 3'b100,
    INCR8  = 3'b101,
    WRAP16 = 3'b110,
    INCR16 = 3'b111
  } ahb_burst_type;

  // HTRANS encodings: IDLE = no transfer, NONSEQ = first beat of a burst, SEQ = later beats
  typedef enum logic [1:0] {
    AHB_IDLE   = 2'b00,
    AHB_BUSY   = 2'b01,
    AHB_NONSEQ = 2'b10,
    AHB_SEQ    = 2'b11
  } ahb_trans_type;

  // HSIZE encodings: bytes per beat = 2^HSIZE. HYDRA always moves 32-bit words (WORD)
  typedef enum logic [2:0] {
    BYTE   = 3'b000,
    HALF   = 3'b001,
    WORD   = 3'b010,
    DOUBLE = 3'b011,
    QUAD   = 3'b100,
    OCTA   = 3'b101,
    HEXA   = 3'b110,
    KILO   = 3'b111
  } ahb_size_type;

  // -------------------------Parameters-------------------------
  // Bus widths; rv32gc Wally uses 32-bit addresses and a 32-bit AHB data bus
  parameter  int unsigned   ADDR_WIDTH  = 32;
  parameter  int unsigned   DATA_WIDTH  = 32;

  // Mode B block dimensions for 32-bit elements: 8 rows x 16 columns
  parameter  int unsigned   BLOCK_ROWS  = 8;
  parameter  int unsigned   BLOCK_COLS  = 16;

  // Burst used by the AHB master FSM; one 16-beat burst reads one row of a Mode B block
  parameter  ahb_burst_type BURST_TYPE  = INCR16;
  // Mode C output width in bits (INT32 -> INT8, so 4 results are packed per output word)
  parameter  int unsigned   QUANT_DIM   = 8;
  // Mode E window (power of 2). Override at compile time with +define+HYDRA_POOL_SIZE=<n>
`ifndef HYDRA_POOL_SIZE
  `define HYDRA_POOL_SIZE 4
`endif
  parameter  int unsigned   POOL_SIZE   = `HYDRA_POOL_SIZE;
  // Mode E 2D pooling: most output columns per row (W / POOL_SIZE). Sizes the row of
  // partial accumulators, so the input row width W can be at most POOL_SIZE * MAX_POOL_COLS.
  // Override at compile time with +define+HYDRA_MAX_POOL_COLS=<n>
`ifndef HYDRA_MAX_POOL_COLS
  `define HYDRA_MAX_POOL_COLS 64
`endif
  parameter  int unsigned   MAX_POOL_COLS = `HYDRA_MAX_POOL_COLS;

  // Scratchpad has 32 KB at 32-bit words
  parameter  int unsigned   MEM_SIZE    = 8192;

  // Derived sizes: bytes per MMR register / word, bits to index a bit within a word, scratchpad bytes
  localparam int unsigned   REG_STRIDE  = DATA_WIDTH / 8;
  localparam int unsigned   DATA_BITS   = $clog2(DATA_WIDTH);
  localparam int unsigned   SCRATCH_BYTES = 4 * MEM_SIZE;

  // LEN counts source words. The largest useful LEN fills the scratchpad in the
  // mode with the biggest source-to-output reduction (B: 1, C: DATA_WIDTH/QUANT_DIM,
  // E: POOL_SIZE in 1D and POOL_SIZE^2 in 2D)
  localparam int unsigned   MAX_REDUCE  = (POOL_SIZE * POOL_SIZE > DATA_WIDTH / QUANT_DIM) ?
                                          POOL_SIZE * POOL_SIZE : DATA_WIDTH / QUANT_DIM;
  localparam int unsigned   MAX_LEN     = MEM_SIZE * MAX_REDUCE;
  localparam int unsigned   LEN_WIDTH   = $clog2(MAX_LEN + 1);
  // Beats per AHB burst, and the counter widths derived from it and from POOL_SIZE
  localparam int unsigned   NUM_BEATS   = getLen_fn(BURST_TYPE);
  localparam int unsigned   BEATS_WIDTH = $clog2(NUM_BEATS);
  localparam int unsigned   POOL_BITS   = $clog2(POOL_SIZE);
  // Bits to index one window of a row in Mode E 2D (at least 1 so the vector is legal)
  localparam int unsigned   WIN_BITS    = (MAX_POOL_COLS > 1) ? $clog2(MAX_POOL_COLS) : 1;

  // -------------------------HYDRA Typedefs-------------------------
  // CTRL.MODE field values. Mode A is reserved (accepted but not implemented: the FSM returns
  // to IDLE at once). There is no Mode D
  typedef enum logic [2:0] {
    IDLE   = 3'b000,
    MODE_A = 3'b001,  // scatter-gather
    MODE_B = 3'b010,  // matrix transposition
    MODE_C = 3'b011,  // quantization
    MODE_E = 3'b100   // reduction/pooling
  } hydra_mode;

  // CTRL.REDUCE_OP field values for Mode E. All are signed; AVG is the window sum >>> log2(window)
  typedef enum logic [1:0] {
    POOL_SUM = 2'b00,
    POOL_MAX = 2'b01,
    POOL_MIN = 2'b10,
    POOL_AVG = 2'b11
  } hydra_reduce_op;

  // MMR byte offsets from HYDRA_MMR_BASE, one 32-bit register each
  typedef enum logic [7:0] {
    CTRL   = 8'(0 * REG_STRIDE),
    SRC    = 8'(1 * REG_STRIDE),
    DST    = 8'(2 * REG_STRIDE),
    LEN    = 8'(3 * REG_STRIDE),
    STATUS = 8'(4 * REG_STRIDE),
    COLS   = 8'(5 * REG_STRIDE)   // Mode E 2D: input row width W in words
  } hydra_mmr_map;

  // -------------------------Constants Declarations-------------------------
  // Corner cases for MODE C
  const
  logic signed [DATA_WIDTH-1:0]
  // Saturation test vectors for quant_fn(), used by the testbench
  corner_vals[] = '{
      {{(DATA_WIDTH - 1) {1'b0}}, 1'b1},  // +1 (no clip)
      {1'b0, {(DATA_WIDTH - 1) {1'b1}}},  // maximum positive (clip)
      {DATA_WIDTH{1'b1}},  // -1 (no clip)
      {1'b1, {(DATA_WIDTH - 1) {1'b0}}}  // minimum negative (clip)
  };

  // -------------------------Functions Declarations-------------------------
  // Number of beats in a fixed-length AHB burst (INCR is treated as a single beat)
  function automatic int getLen_fn(ahb_burst_type b);
    case (b)
      SINGLE:  return 1;
      INCR4:   return 4;
      INCR8:   return 8;
      INCR16:  return 16;
      default: return 1;
    endcase
  endfunction

  // Quantize a [DATA_WIDTH-1:0] signal to QUANT_DIM bits using 
  // power-of-two shift.
  //      scale_shift : arithmetic right-shift amount [0:DATA_WIDTH-1]
  //      signed_out  : 1 = INT_QUANT_DIM [-2^(QUANT_DIM-1),2^(QUANT_DIM-1)-1], 
  //                    0 = UINT_QUANT_DIM [0,2^(QUANT_DIM)-1]
  //      round_en    : 1 = add rounding correction before shift
  function automatic logic [QUANT_DIM-1:0] quant_fn(logic [DATA_WIDTH-1:0] src,
                                                    logic [DATA_BITS-1:0] scale_shift,
                                                    logic signed_out, logic round_en);
    // one extra bit to absorb rounding carry safely
    logic signed [DATA_WIDTH:0] val, rounded, scaled;
    logic neg, ovf_signed, ovf_unsigned;

    val = {src[DATA_WIDTH-1], src};  // sign-extend
    // if rounded is enabled, add half of target scale to improve accuracy
    rounded = (round_en && |scale_shift)
                    ? val + ({{DATA_WIDTH{1'b0}}, 1'b1} << (scale_shift - 1))
                    : val;
    scaled = rounded >>> scale_shift;

    // Overflow checks: for a signed result, every bit from QUANT_DIM-1 up must equal the sign
    // bit; for an unsigned result, no bit above QUANT_DIM-1 may be set (negatives saturate to 0)
    neg = scaled[DATA_WIDTH];
    ovf_signed = |scaled[DATA_WIDTH:QUANT_DIM-1] && ~&scaled[DATA_WIDTH:QUANT_DIM-1];
    ovf_unsigned = |scaled[DATA_WIDTH:QUANT_DIM];

    // Saturate to the most positive/negative representable value, otherwise keep the low bits
    if (signed_out && ovf_signed) return {neg, {(QUANT_DIM - 1) {~neg}}};
    else if (!signed_out && ovf_unsigned) return {QUANT_DIM{~neg}};
    else return scaled[QUANT_DIM-1:0];
  endfunction

  // One step of the Mode E reduction: fold elem into the running window result acc.
  //      first : 1 = elem is the first word of a window, so it starts a new result
  //      op    : MAX/MIN compare as signed; SUM and AVG both accumulate (the AVG shift is
  //              applied by hydra_transform once the window is complete)
  function automatic logic [DATA_WIDTH-1:0] reduce_fn(
      logic [DATA_WIDTH-1:0] acc, logic [DATA_WIDTH-1:0] elem, hydra_reduce_op op, logic first);
    logic signed [DATA_WIDTH-1:0] s_acc, s_elem;
    // Signed views so MAX/MIN compare two's-complement values
    s_acc  = $signed(acc);
    s_elem = $signed(elem);
    // The first word of a window starts the result, whatever the op
    if (first) begin
      return elem;
    end
    case (op)
      // Otherwise keep the larger (MAX) or smaller (MIN) value, or add (SUM and AVG)
      POOL_MAX: return (s_elem > s_acc) ? elem : acc;
      POOL_MIN: return (s_elem < s_acc) ? elem : acc;
      default:  return acc + elem;
    endcase
  endfunction

endpackage
