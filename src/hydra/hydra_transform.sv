//////////////////////////////////////////////////////////////////////////////////////////////////
// hydra_transform.sv
//
// Author: Giovanni Sirtori <gs86@rice.edu>
//
// Description: Implements the AHB master state machine and the 
// dual-MBTB ping-pong buffer for Mode B (matrix transposition) 
// and the combinational quantization pipeline for Mode C.
//
// Mode E: streaming signed reduction (SUM/MAX/MIN/AVG) over 1D
// windows of POOL_SIZE words, or 2D POOL_SIZE x POOL_SIZE windows.
// Results go to the scratchpad through a private write port.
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
module hydra_transform (
    input logic clk,
    input logic rst_n,

    // MODE C quantization parameters
    input logic           [DATA_BITS-1:0] scale_shift,
    input logic                           signed_out,
    input logic                           round_en,
    input hydra_reduce_op                 reduce_op,
    // MODE E 2D pooling: k x k windows (k = POOL_SIZE) over a row-major image pool_cols wide
    input logic                           pool_2d,
    input logic           [LEN_WIDTH-1:0] pool_cols,


    // Control from MMR
    input logic                       start,
    input hydra_mode                  mode,
    input logic      [ADDR_WIDTH-1:0] src_addr,
    input logic      [ADDR_WIDTH-1:0] dst_addr,
    input logic      [ LEN_WIDTH-1:0] length,    // number of 32-bit words

    // Arbiter
    input  logic HREADY,
    output logic HBUSREQ,

    // AHB-Lite master port
    output logic [ADDR_WIDTH-1:0] HADDR,
    output logic [           2:0] HBURST,
    output logic [           2:0] HSIZE,
    output logic [           1:0] HTRANS,
    output logic [DATA_WIDTH-1:0] HWDATA,
    output logic                  HWRITE,
    input  logic [DATA_WIDTH-1:0] HRDATA,
    input  logic                  HRESP,

    // Scratchpad sideband write port
    output logic                  SCRATCH_WE,
    output logic [ADDR_WIDTH-1:0] SCRATCH_WADDR,
    output logic [DATA_WIDTH-1:0] SCRATCH_WDATA,

    // Status
    output logic [BEATS_WIDTH-1:0] currBeat,
    output logic                   done,
    output logic                   error,
    output logic                   busy
);

  localparam AHB_SIZE = $clog2(DATA_WIDTH / 8);  // AHB size encoding for 32-bit words
  // Mode B: words per 8x16 block, and the bits to index one of them
  localparam NUM_ELEMS = BLOCK_ROWS * BLOCK_COLS;
  localparam ELEM_WIDTH = $clog2(NUM_ELEMS);
  // Mode C: INT8 results packed per output word (4), and how many output words one Mode B-sized
  // block of 128 inputs produces (QUANT_WIDTH = 32)
  localparam QUANT_DEPTH = DATA_WIDTH / QUANT_DIM;
  localparam QUANT_BITS = $clog2(QUANT_DEPTH);
  localparam QUANT_WIDTH = NUM_ELEMS / QUANT_DEPTH;
  localparam QUANT_SIZE = $clog2(QUANT_WIDTH);
  localparam TRANSP_START = (BLOCK_ROWS - 1) * (BLOCK_COLS - 1);      // we can start writing scratchpad before first buffer is full
  // Index widths for the Mode B buffers, and for the burst counter (LEN words / NUM_BEATS)
  localparam ROWS_WIDTH = $clog2(BLOCK_ROWS);
  localparam COLS_WIDTH = $clog2(BLOCK_COLS);
  localparam BURST_WIDTH = LEN_WIDTH - BEATS_WIDTH;

  logic [ DATA_WIDTH-1:0] mbtb_buffer_a[0:BLOCK_ROWS-1][0:BLOCK_COLS-1];  // Buffer A for Mode B
  logic [ DATA_WIDTH-1:0] mbtb_buffer_b[0:BLOCK_ROWS-1][0:BLOCK_COLS-1];  // Buffer B for Mode B
  // Read-side (fill) counters: position in the block, beat in the burst, burst number, buffer row/col
  logic [ ELEM_WIDTH-1:0] pos_mat;
  logic [BEATS_WIDTH-1:0] beat;
  logic [BURST_WIDTH-1:0] burst;
  logic [ ROWS_WIDTH-1:0] row;
  logic [ COLS_WIDTH-1:0] col;
  // Write-side (drain) counters for Mode B: buffer row/col being written out to the scratchpad
  logic [ ROWS_WIDTH-1:0] SCRATCH_row;
  logic [ COLS_WIDTH-1:0] SCRATCH_col;
  // count: source words received; SCRATCH_count: Mode B words written; offset: byte offset of
  // the current output block in the scratchpad
  logic [LEN_WIDTH-1:0] count, SCRATCH_count;
  logic [   LEN_WIDTH:0] offset;
  logic [ADDR_WIDTH-1:0] next_HADDR;  // next AHB address (see AHB_SIGNALS)
  // Mode C packing state: byte slot in the output word, output word in the block, packed bytes
  logic [QUANT_BITS-1:0] count_bytes;
  logic [QUANT_SIZE-1:0] quant_curr;
  logic [DATA_WIDTH-1:0] quant;
  // Mode E 1D state: position in the window, output index, running result (and its next value)
  logic [ POOL_BITS-1:0] pool_count;
  logic [ LEN_WIDTH-1:0] pool_idx;
  logic [DATA_WIDTH-1:0] accum;
  logic [DATA_WIDTH-1:0] next_accum;
  logic signed [DATA_WIDTH-1:0] avg_out;  // separate signed signal so >>> stays arithmetic
  // MODE E 2D: the input streams row by row, so the W/k windows of a band of k rows are all
  // open at once. pool_line keeps one partial result per window; pool_count is the column
  // within the window, win_col the window, row_k the row within the band.
  logic [DATA_WIDTH-1:0] pool_line[0:MAX_POOL_COLS-1];
  logic [  WIN_BITS-1:0] win_col;
  logic [ POOL_BITS-1:0] row_k;
  logic [ LEN_WIDTH-1:0] cols_k;          // windows per row = pool_cols / k
  logic                  win_last_col;    // current word is in the last window of its row
  logic                  pool2d_bad_end;  // stream ended mid-band: rows not a multiple of k
  // Next-cycle values of the registered AHB master outputs
  logic [2:0] next_HBURST, next_HSIZE;
  logic [1:0] next_HTRANS;
  logic       next_HBUSREQ;
  // Descriptor checks done when START arrives: bad LEN/COLS for the mode, or output past the
  // end of the scratchpad
  logic       invalid_length;
  logic       out_of_bounds;
  logic [ LEN_WIDTH-1:0] out_words;
  logic [  ADDR_WIDTH:0] out_end;
  // first_trans: the first NONSEQ is not issued yet; start_fill: data beats have begun.
  // fill_sel / drain_sel: which Mode B ping-pong buffer is being filled / drained.
  // done_read: the last source word has been received; done: the transfer is complete
  logic first_trans, start_fill;
  logic fill_sel, drain_sel;
  logic next_done_read, done_read, next_done;

  // AHB master FSM. BUSY: reading the source (and writing results). FLUSH: Mode B only,
  // draining the last buffered block after the reads end. ERROR: one-cycle halt that raises
  // STATUS.ERROR, then IDLE
  typedef enum logic [1:0] {
    IDLE,
    BUSY,
    FLUSH,
    ERROR
  } bus_state_type;
  bus_state_type state, next_state;

  // Beat number goes to the arbiter, which only preempts at the end of a burst
  assign currBeat = beat;
  // The master port only reads; all results go to the scratchpad sideband port
  assign HWRITE = 1'b0;
  assign HWDATA = '0;
  assign next_done_read   = (count == length-1) && HREADY && (state == BUSY); // done reading when last word of last column is read from AHB
  // Scratchpad words written by this transfer must fit between dst_addr and the end of the scratchpad
  // (dst_addr is relative to SCRATCH_BASE, so a dst below the base wraps large and is also caught)
  always_comb begin
    case (mode)
      MODE_B:  out_words = length;
      MODE_C:  out_words = length >> QUANT_BITS;
      MODE_E:  out_words = pool_2d ? (length >> (2 * POOL_BITS)) : (length >> POOL_BITS);
      default: out_words = '0;
    endcase
  end
  // Byte just past the last output word; also derive the windows per row for 2D pooling
  assign out_end          = dst_addr + out_words * REG_STRIDE;
  assign out_of_bounds    = out_end > SCRATCH_BYTES;
  assign cols_k           = pool_cols >> POOL_BITS;
  assign win_last_col     = (LEN_WIDTH'(win_col) == cols_k - 1);
  // 2D needs whole windows across (W % k == 0), at most MAX_POOL_COLS windows per row, and
  // whole k x k windows overall. LEN % (k*W) would need a divider, so a final band with fewer
  // than k rows is instead caught when the last word arrives (pool2d_bad_end)
  assign invalid_length   = start && ((length == '0) || ((mode == MODE_B) && (length[ELEM_WIDTH-1:0] != '0))  ||
                                                          ((mode == MODE_C) && (length[QUANT_BITS-1:0] != '0)) ||
                                                          ((mode == MODE_E) && (length[POOL_BITS-1:0] != '0))  ||
                                                          ((mode == MODE_E) && pool_2d &&
                                                           ((length[2*POOL_BITS-1:0] != '0) || (pool_cols == '0) ||
                                                            (pool_cols[POOL_BITS-1:0] != '0) ||
                                                            (cols_k > MAX_POOL_COLS)))                         ||
                                                          out_of_bounds);
  // Checked only on the last word itself: the arbiter can hold the grant after it, and then
  // next_done_read repeats in the next cycle with the counters already wrapped
  assign pool2d_bad_end   = (mode == MODE_E) && pool_2d && next_done_read && !done_read &&
                            !((pool_count == POOL_SIZE - 1) && (row_k == POOL_SIZE - 1) && win_last_col);
  // STATUS.ERROR / BUSY sources for the MMR
  assign error = (state == ERROR);
  // Includes the `start` cycle so there is no gap between accepting START and entering BUSY
  assign busy = (state == BUSY) || (state == FLUSH) || start;
  // Simulation-only diagnostics: explain why a START was rejected
  always_ff @(posedge clk) begin
    if (rst_n && start) begin
      if (invalid_length) begin
        $display("\t[ERROR] Fatal error occurred in hydra_transform:");
        $display("\t\tGot `length`: %0d, `dst_addr`: %0h.", length, dst_addr);
        if (out_of_bounds)
          $display("\t\tOutput ends at scratchpad byte %0h, past its %0d-byte size.", out_end, SCRATCH_BYTES);
        else if (mode == MODE_E && pool_2d)
          $display("\t\tExpected: COLS a non-zero multiple of %0d and at most %0d, LEN a multiple of %0d (got COLS = %0d).",
                   POOL_SIZE, POOL_SIZE * MAX_POOL_COLS, POOL_SIZE * POOL_SIZE, pool_cols);
        else
          $display("\t\tExpected: non-zero multiple of %0d.",
                   mode == MODE_B ? NUM_ELEMS : QUANT_DEPTH);
      end
    end
  end

  // Next-state logic. An AHB error, a rejected descriptor or a truncated 2D image always wins
  always_comb begin : NEXT_STATE_SIGNALS
    next_state = state;

    if (HRESP || invalid_length || pool2d_bad_end)
      next_state = ERROR;  // if any AHB error response is received, go to error halt
    else begin
      if (done) $display(" [HYDRA]: Mode %0d finished", mode);
      case (state)
        // Only a new START leaves IDLE. The arbiter can hold the grant (HREADY) for a few
        // cycles after a transfer, which must not restart the FSM
        IDLE: begin
          if (start) $display(" [HYDRA]: Mode %0d started", mode);
          next_state = start ? BUSY : IDLE;
        end
        // Leave BUSY once the last word is read; Mode B still has a buffered block to drain
        BUSY: begin
          case (mode)
            // reserved: not implemented, returns to IDLE
            MODE_A:  next_state = IDLE;
            MODE_B:  next_state = done_read ? FLUSH : BUSY;
            MODE_C:  next_state = done_read ? IDLE : BUSY;
            MODE_E:  next_state = done_read ? IDLE : BUSY;
            default: next_state = IDLE;
          endcase
        end
        // Mode B drain of the final block, then IDLE; ERROR lasts one cycle
        FLUSH: next_state = done ? IDLE : FLUSH;
        ERROR: next_state = IDLE;
      endcase
    end
  end

  always_comb begin : AHB_SIGNALS
    // Request the bus from a valid START until the last word is read (or an error occurs)
    next_HBUSREQ    = (!invalid_length && start) ? 1 : ((done_read || next_state == ERROR) ? 0 : HBUSREQ);
    // By default hold the current address phase; burst and size are constant
    next_HADDR = HADDR;
    next_HBURST = BURST_TYPE;
    next_HSIZE = AHB_SIZE;
    next_HTRANS = HTRANS;

    if (state == BUSY) begin
      // Advance only while granted and the bus is not stalled
      if (HREADY) begin
        // First transfer: NONSEQ at the source base address
        if (first_trans) begin
          next_HADDR  = src_addr;
          next_HTRANS = AHB_NONSEQ;
        // Later transfers: address of the next word (burst base + beat offset + 4). Bursts are
        // SEQ inside, NONSEQ at the start of each new burst, and IDLE after the last word
        end else if (!done_read) begin
          next_HADDR = src_addr + (burst << (COLS_WIDTH + 2)) + (beat << 2) + 4;
          next_HTRANS = (beat == NUM_BEATS-1) ? ((count == length-1) ? AHB_IDLE : AHB_NONSEQ) : AHB_SEQ;
        end
      end
    // Outside BUSY the master drives an IDLE transfer
    end else begin
      next_HADDR  = '0;
      next_HTRANS = AHB_IDLE;
    end
  end

  always_comb begin : SCRATCHPAD_SIGNALS
    // Defaults: no write, accumulator holds its value
    SCRATCH_WADDR = '0;
    SCRATCH_WE    = 0;
    SCRATCH_WDATA = '0;
    next_done     = 0;
    next_accum    = accum;
    avg_out       = '0;

    case (mode)
      MODE_B: begin
        // Drain: read the buffer in fill order and write each word to its transposed address
        // (row r, col c of a block goes to word c * BLOCK_ROWS + r), plus the block's offset.
        // Writes start once the fill is TRANSP_START words ahead, and continue in FLUSH
        SCRATCH_WADDR = dst_addr + (SCRATCH_col << (ROWS_WIDTH + 2)) + (SCRATCH_row << 2) + offset;
        SCRATCH_WE = ((state == BUSY) && HREADY && (count > TRANSP_START)) || (next_state == FLUSH);
        SCRATCH_WDATA   = drain_sel ? mbtb_buffer_a[SCRATCH_row][SCRATCH_col] : mbtb_buffer_b[SCRATCH_row][SCRATCH_col];
        // if (drain_sel)
        //     $display("scratch[%0d, %0d] <= mbtb_buffer_a[%0d][%0d] = %0h", SCRATCH_WADDR/32, (SCRATCH_WADDR/4)%8, SCRATCH_row, SCRATCH_col, mbtb_buffer_a[SCRATCH_row][SCRATCH_col]);
        // else
        //     $display("scratch[%0d, %0d] <= mbtb_buffer_b[%0d][%0d] = %0h", SCRATCH_WADDR/32, (SCRATCH_WADDR/4)%8, SCRATCH_row, SCRATCH_col, mbtb_buffer_b[SCRATCH_row][SCRATCH_col]);
        // Mode B is done when the last word is drained, not when it is read
        next_done = (SCRATCH_count == length - 1) && SCRATCH_WE;
      end
      MODE_C: begin
        // Pack QUANT_DEPTH INT8 results per word: write when the last byte slot arrives, combining the
        // new quantized byte with the three already held in quant
        SCRATCH_WADDR = dst_addr + (quant_curr << 2) + offset;
        SCRATCH_WE = (state == BUSY) && HREADY && (count_bytes == QUANT_DEPTH - 1);
        SCRATCH_WDATA = {
          quant_fn(HRDATA, scale_shift, signed_out, round_en), quant[DATA_WIDTH-QUANT_DIM-1:0]
        };
        next_done = next_done_read;
      end
      MODE_E: begin
        // Mode E: next_accum folds the incoming word into its window; the result is written on the
        // window's last word (AVG divides by the window size with an arithmetic shift)
        if (pool_2d) begin
          // Fold the word into its window's partial result; a window's first word restarts it
          next_accum = reduce_fn(pool_line[win_col], HRDATA, reduce_op,
                                 (row_k == 0) && (pool_count == 0));
          SCRATCH_WE = (state == BUSY) && HREADY && (pool_count == POOL_SIZE - 1) &&
                       (row_k == POOL_SIZE - 1);
          // Inside the ternary the unsigned branch would turn $signed(...) >>> into a logical shift
          avg_out    = $signed(next_accum) >>> (2 * POOL_BITS);
        // 1D: one window of POOL_SIZE consecutive words at a time, held in accum
        end else begin
          next_accum = reduce_fn(accum, HRDATA, reduce_op, pool_count == 0);
          SCRATCH_WE = (state == BUSY) && HREADY && (pool_count == POOL_SIZE - 1);
          avg_out    = $signed(next_accum) >>> POOL_BITS;
        end
        // Windows complete in output order in both cases, so outputs are packed contiguously
        SCRATCH_WADDR = dst_addr + (pool_idx << 2);
        SCRATCH_WDATA = (reduce_op == POOL_AVG) ? avg_out : next_accum;
        next_done     = next_done_read;
      end
    endcase
  end

  always_ff @(posedge clk) begin
    // Reset: FSM idle, bus outputs idle, all counters cleared
    if (!rst_n) begin
      state         <= IDLE;  // FSM state and bus outputs
      HBUSREQ       <= 0;
      HADDR         <= '0;
      HBURST        <= '0;
      HSIZE         <= '0;
      HTRANS        <= AHB_IDLE;
      first_trans   <= 1;  // transfer flags and Mode B buffer selects
      start_fill    <= 0;
      fill_sel      <= 0;
      drain_sel     <= 0;
      count         <= '0;  // source word counter
      count_bytes   <= '0;  // Mode C packing
      quant_curr    <= '0;
      pool_count    <= '0;  // Mode E window state
      pool_idx      <= '0;
      accum         <= '0;
      win_col       <= '0;
      row_k         <= '0;
      quant         <= '0;
      pos_mat       <= '0;  // Mode B fill position and burst/beat counters
      beat          <= '0;
      burst         <= '0;
      col           <= '0;
      row           <= '0;
      offset        <= '0;  // output block offset (Modes B and C)
      SCRATCH_count <= '0;  // Mode B drain position
      SCRATCH_row   <= '0;
      SCRATCH_col   <= '0;
      done_read     <= 0;
      done          <= 0;
    end else begin
      // Register the next-state and next-bus-output values
      state     <= next_state;
      HBUSREQ   <= next_HBUSREQ;
      HADDR     <= next_HADDR;
      HBURST    <= next_HBURST;
      HSIZE     <= next_HSIZE;
      HTRANS    <= next_HTRANS;
      done_read <= next_done_read;
      done      <= next_done || error;  // an error also ends the transfer

      // While IDLE, reset every per-transfer counter so the next START begins clean
      if (state == IDLE) begin
        done_read     <= 0;  // transfer flags and Mode B buffer selects
        done          <= 0;
        first_trans   <= 1;
        start_fill    <= 0;
        fill_sel      <= 0;
        drain_sel     <= 0;
        count         <= '0;  // source word counter
        count_bytes   <= '0;  // Mode C packing
        quant_curr    <= '0;
        pool_count    <= '0;  // Mode E window state
        pool_idx      <= '0;
        accum         <= '0;
        win_col       <= '0;
        row_k         <= '0;
        quant         <= '0;
        pos_mat       <= '0;  // Mode B fill position and burst/beat counters
        beat          <= '0;
        burst         <= '0;
        col           <= '0;
        row           <= '0;
        offset        <= '0;  // output block offset (Modes B and C)
        SCRATCH_count <= '0;  // Mode B drain position
        SCRATCH_row   <= '0;
        SCRATCH_col   <= '0;
      end else begin
        // The first NONSEQ has gone out; data beats start with the first SEQ
        first_trans <= (HTRANS == AHB_NONSEQ) ? 0 : first_trans;
        start_fill  <= (HTRANS == AHB_SEQ) ? 1 : start_fill;

        // Counters advance only on a bus cycle HYDRA owns (HREADY) or while Mode B flushes
        if ((((mode == MODE_B) || (mode == MODE_C) || (mode == MODE_E)) && HREADY) || (next_state == FLUSH)) begin
          if (state == BUSY) begin
            // Beat within the burst (held at 0 until the first transfer is out)
            beat <= (beat == NUM_BEATS - 1) ? '0 : (!first_trans ? beat + 1 : beat);
            // A source word is on HRDATA this cycle: count it and hand it to the mode's datapath
            if (start_fill || (HTRANS == AHB_SEQ)) begin
              // Word count saturates at the last word; block position and burst number advance with it
              count   <= (count == length - 1) ? count : count + 1;
              pos_mat <= (pos_mat == NUM_ELEMS - 1) ? '0 : pos_mat + 1;
              burst   <= (count == length - 1) ? '0 : ((beat == NUM_BEATS - 1) ? burst + 1 : burst);

              // Fill: store row-major into the buffer picked by fill_sel (1 = A, 0 = B), switching
              // buffers after each full block
              if (mode == MODE_B) begin
                col <= (col == BLOCK_COLS - 1) ? '0 : col + 1;
                row <= (col == BLOCK_COLS - 1) ? ((row == BLOCK_ROWS - 1) ? '0 : row + 1) : row;
                fill_sel                <= (pos_mat == NUM_ELEMS-1) ? !fill_sel : fill_sel;     // toggle buffer after each block
                mbtb_buffer_a[row][col] <= fill_sel ? HRDATA : mbtb_buffer_a[row][col];
                mbtb_buffer_b[row][col] <= !fill_sel ? HRDATA : mbtb_buffer_b[row][col];
              // Quantize the word into its byte slot; move to the next output word every QUANT_DEPTH words
              end else if (mode == MODE_C) begin
                count_bytes <= (count_bytes == QUANT_DEPTH - 1) ? '0 : count_bytes + 1;
                quant_curr                                  <= (count_bytes == QUANT_DEPTH-1) ? ((quant_curr == QUANT_WIDTH-1) ? '0 : quant_curr + 1) : quant_curr;
                quant[count_bytes*QUANT_DIM+:QUANT_DIM] <= quant_fn(
                    HRDATA, scale_shift, signed_out, round_en
                );  // function quant_fn() defined in hydra_pkg.sv
              // Step through the window; 2D also tracks the window column and the row within the band
              end else if (mode == MODE_E) begin
                pool_count <= (pool_count == POOL_SIZE - 1) ? '0 : pool_count + 1'b1;
                if (pool_2d) begin
                  // 2D: save the window's partial result and count the outputs written
                  pool_line[win_col] <= next_accum;
                  pool_idx <= SCRATCH_WE ? pool_idx + 1'b1 : pool_idx;
                  // End of this window's columns: move to the next window, or wrap to the next row of the band
                  if (pool_count == POOL_SIZE - 1) begin
                    win_col <= win_last_col ? '0 : win_col + 1'b1;
                    if (win_last_col) row_k <= (row_k == POOL_SIZE - 1) ? '0 : row_k + 1'b1;
                  end
                // 1D: one output per POOL_SIZE words
                end else begin
                  pool_idx <= (pool_count == POOL_SIZE - 1) ? pool_idx + 1'b1 : pool_idx;
                  accum    <= next_accum;
                end
              end
            end
          end
          // Write-side bookkeeping after each scratchpad write
          if (SCRATCH_WE) begin
            // Advance the drain position; after a full block switch buffers and move the output offset
            if (mode == MODE_B) begin
              drain_sel       <= (SCRATCH_count == length-1)      ? 0 : ((SCRATCH_count[ELEM_WIDTH-1:0] == NUM_ELEMS-1 && SCRATCH_WE) ? !drain_sel : drain_sel);

              offset          <= (SCRATCH_count[ELEM_WIDTH-1:0] == NUM_ELEMS-1 && SCRATCH_WE) ? offset + NUM_ELEMS*4 : offset;
              SCRATCH_count <= (SCRATCH_count == length - 1) ? '0 : SCRATCH_count + 1;
              SCRATCH_col <= (SCRATCH_col == BLOCK_COLS - 1) ? '0 : SCRATCH_col + 1;
              SCRATCH_row     <= (SCRATCH_col == BLOCK_COLS-1)    ? ((SCRATCH_row == BLOCK_ROWS-1) ? '0 : SCRATCH_row + 1) : SCRATCH_row;
            // Mode C moves the output offset to the next block after QUANT_WIDTH words
            end else if (mode == MODE_C)
              offset <= (quant_curr == QUANT_WIDTH-1) ? offset + QUANT_WIDTH*QUANT_DEPTH : offset;
          end
        end
      end
    end
  end

endmodule
