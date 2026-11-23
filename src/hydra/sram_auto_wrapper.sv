//////////////////////////////////////////////////////////////////////////////////////////////////
// sram_auto_wrapper.sv
//
// Author: Matthew Nutt <mcn5@rice.edu>
//
// Description: Implements a wrapper that instantiates multiple ASAP7 SRAM macros
// and provides transparent access, as though the wrapper is a monolithic macro.
// Instantiate with sram_auto_wrapper #( .TOTAL_DEPTH(...), .TOTAL_WIDTH(...) ) (...);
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

// ============================================================================
// Module: sram_macro_dispatch
// Description: Internal helper module that maps chosen MACRO_DEPTH and 
//              MACRO_WIDTH parameters directly to the hard macro instance.
// ============================================================================
module sram_macro_dispatch #(
  parameter int MACRO_DEPTH = 1024,
  parameter int MACRO_WIDTH = 32
)(
  input  logic                            clk,
  input  logic [$clog2(MACRO_DEPTH)-1:0]  ADDRESS,
  input  logic [MACRO_WIDTH-1:0]          wd,
  input  logic                            banksel,
  input  logic                            read,
  input  logic                            write,
  output logic [MACRO_WIDTH-1:0]          dataout
);

  generate
    case ({MACRO_DEPTH, MACRO_WIDTH})
      // ----------------------------------------------------------------------
      // 256-Word Macros (64x4)
      // ----------------------------------------------------------------------
      {32'd256, 32'd16}: srambank_64x4x16_6t122 dispatch_inst_64x4x16 (.clk(clk), .ADDRESS(ADDRESS[7:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      {32'd256, 32'd18}: srambank_64x4x18_6t122 dispatch_inst_64x4x18 (.clk(clk), .ADDRESS(ADDRESS[7:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      {32'd256, 32'd20}: srambank_64x4x20_6t122 dispatch_inst_64x4x20 (.clk(clk), .ADDRESS(ADDRESS[7:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      {32'd256, 32'd32}: srambank_64x4x32_6t122 dispatch_inst_64x4x32 (.clk(clk), .ADDRESS(ADDRESS[7:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      {32'd256, 32'd34}: srambank_64x4x34_6t122 dispatch_inst_64x4x34 (.clk(clk), .ADDRESS(ADDRESS[7:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      {32'd256, 32'd36}: srambank_64x4x36_6t122 dispatch_inst_64x4x36 (.clk(clk), .ADDRESS(ADDRESS[7:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      {32'd256, 32'd40}: srambank_64x4x40_6t122 dispatch_inst_64x4x40 (.clk(clk), .ADDRESS(ADDRESS[7:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      {32'd256, 32'd48}: srambank_64x4x48_6t122 dispatch_inst_64x4x48 (.clk(clk), .ADDRESS(ADDRESS[7:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      {32'd256, 32'd64}: srambank_64x4x64_6t122 dispatch_inst_64x4x64 (.clk(clk), .ADDRESS(ADDRESS[7:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      {32'd256, 32'd72}: srambank_64x4x72_6t122 dispatch_inst_64x4x72 (.clk(clk), .ADDRESS(ADDRESS[7:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      {32'd256, 32'd74}: srambank_64x4x74_6t122 dispatch_inst_64x4x74 (.clk(clk), .ADDRESS(ADDRESS[7:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      {32'd256, 32'd80}: srambank_64x4x80_6t122 dispatch_inst_64x4x80 (.clk(clk), .ADDRESS(ADDRESS[7:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));

      // ----------------------------------------------------------------------
      // 512-Word Macros (128x4)
      // ----------------------------------------------------------------------
      {32'd512, 32'd16}: srambank_128x4x16_6t122 dispatch_inst_128x4x16 (.clk(clk), .ADDRESS(ADDRESS[8:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      {32'd512, 32'd18}: srambank_128x4x18_6t122 dispatch_inst_128x4x18 (.clk(clk), .ADDRESS(ADDRESS[8:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      {32'd512, 32'd20}: srambank_128x4x20_6t122 dispatch_inst_128x4x20 (.clk(clk), .ADDRESS(ADDRESS[8:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      {32'd512, 32'd32}: srambank_128x4x32_6t122 dispatch_inst_128x4x32 (.clk(clk), .ADDRESS(ADDRESS[8:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      {32'd512, 32'd34}: srambank_128x4x34_6t122 dispatch_inst_128x4x34 (.clk(clk), .ADDRESS(ADDRESS[8:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      {32'd512, 32'd36}: srambank_128x4x36_6t122 dispatch_inst_128x4x36 (.clk(clk), .ADDRESS(ADDRESS[8:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      {32'd512, 32'd40}: srambank_128x4x40_6t122 dispatch_inst_128x4x40 (.clk(clk), .ADDRESS(ADDRESS[8:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      {32'd512, 32'd48}: srambank_128x4x48_6t122 dispatch_inst_128x4x48 (.clk(clk), .ADDRESS(ADDRESS[8:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      {32'd512, 32'd64}: srambank_128x4x64_6t122 dispatch_inst_128x4x64 (.clk(clk), .ADDRESS(ADDRESS[8:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      {32'd512, 32'd72}: srambank_128x4x72_6t122 dispatch_inst_128x4x72 (.clk(clk), .ADDRESS(ADDRESS[8:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      {32'd512, 32'd74}: srambank_128x4x74_6t122 dispatch_inst_128x4x74 (.clk(clk), .ADDRESS(ADDRESS[8:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      {32'd512, 32'd80}: srambank_128x4x80_6t122 dispatch_inst_128x4x80 (.clk(clk), .ADDRESS(ADDRESS[8:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));

      // ----------------------------------------------------------------------
      // 1024-Word Macros (256x4)
      // ----------------------------------------------------------------------
      {32'd1024, 32'd16}: srambank_256x4x16_6t122 dispatch_inst_256x4x16 (.clk(clk), .ADDRESS(ADDRESS[9:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      {32'd1024, 32'd18}: srambank_256x4x18_6t122 dispatch_inst_256x4x18 (.clk(clk), .ADDRESS(ADDRESS[9:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      {32'd1024, 32'd20}: srambank_256x4x20_6t122 dispatch_inst_256x4x20 (.clk(clk), .ADDRESS(ADDRESS[9:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      {32'd1024, 32'd32}: srambank_256x4x32_6t122 dispatch_inst_256x4x32 (.clk(clk), .ADDRESS(ADDRESS[9:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      {32'd1024, 32'd34}: srambank_256x4x34_6t122 dispatch_inst_256x4x34 (.clk(clk), .ADDRESS(ADDRESS[9:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      {32'd1024, 32'd36}: srambank_256x4x36_6t122 dispatch_inst_256x4x36 (.clk(clk), .ADDRESS(ADDRESS[9:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      {32'd1024, 32'd40}: srambank_256x4x40_6t122 dispatch_inst_256x4x40 (.clk(clk), .ADDRESS(ADDRESS[9:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      {32'd1024, 32'd48}: srambank_256x4x48_6t122 dispatch_inst_256x4x48 (.clk(clk), .ADDRESS(ADDRESS[9:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      {32'd1024, 32'd64}: srambank_256x4x64_6t122 dispatch_inst_256x4x64 (.clk(clk), .ADDRESS(ADDRESS[9:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      {32'd1024, 32'd72}: srambank_256x4x72_6t122 dispatch_inst_256x4x72 (.clk(clk), .ADDRESS(ADDRESS[9:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      {32'd1024, 32'd74}: srambank_256x4x74_6t122 dispatch_inst_256x4x74 (.clk(clk), .ADDRESS(ADDRESS[9:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      {32'd1024, 32'd80}: srambank_256x4x80_6t122 dispatch_inst_256x4x80 (.clk(clk), .ADDRESS(ADDRESS[9:0]), .wd(wd), .banksel(banksel), .read(read), .write(write), .dataout(dataout));
      
      default: initial $error("Unsupported macro depth/width configuration.");
    endcase
  endgenerate

endmodule


// ============================================================================
// Top Module: sram_auto_wrapper
// Description: Fully parameterized wrapper supporting arbitrary depth/width,
//              optional byte-write capability, 1-entry store buffer,
//              read forwarding, and pipeline stall logic.
// ============================================================================
module sram_auto_wrapper #(
  parameter int TOTAL_DEPTH       = 8192,
  parameter int TOTAL_WIDTH       = 32,
  parameter bit BYTE_WRITE_ENABLE = 1
)(
  input  logic                            clk,
  input  logic                            rst_n,       // Active-low reset for buffer state
  input  logic [$clog2(TOTAL_DEPTH)-1:0]  address,
  input  logic [TOTAL_WIDTH-1:0]          write_data,
  input  logic [(TOTAL_WIDTH/8)-1:0]      byte_enable, // 1 bit per byte
  input  logic                            bank_en,
  input  logic                            read_en,
  input  logic                            write_en,
  output logic [TOTAL_WIDTH-1:0]          dataout,
  output logic                            stall        // High when CPU must hold pipeline
);

  // --------------------------------------------------------------------------
  // Constant Functions for Compile-time Optimization
  // --------------------------------------------------------------------------
  function automatic int select_macro_depth(int req_depth);
    if (req_depth >= 1024) return 1024;
    else if (req_depth >= 512) return 512;
    else return 256;
  endfunction

  function automatic int select_macro_width(int req_w);
    int candidate_widths[12] = '{16, 18, 20, 32, 34, 36, 40, 48, 64, 72, 74, 80};
    int best_w = 16;
    int min_allocated = 999999;
    int min_cols = 999999;

    for (int i = 0; i < 12; i++) begin
      int w = candidate_widths[i];
      int cols = (req_w + w - 1) / w; // Ceiling division
      int total_allocated = cols * w;

      // 1. Primary goal: Minimize total allocated width (minimizes bitcell waste)
      // 2. Secondary goal: Minimize column count (fewer hard macro instances)
      if (total_allocated < min_allocated || 
         (total_allocated == min_allocated && cols < min_cols)) begin
        min_allocated = total_allocated;
        min_cols      = cols;
        best_w        = w;
      end
    end
    return best_w;
  endfunction

  // --------------------------------------------------------------------------
  // Grid and Address Parameter Math
  // --------------------------------------------------------------------------
  localparam int MACRO_DEPTH     = select_macro_depth(TOTAL_DEPTH);
  // Lock macro width to 16 bits when byte writes are enabled
  localparam int MACRO_WIDTH     = BYTE_WRITE_ENABLE ? 16 : select_macro_width(TOTAL_WIDTH);

  localparam int NUM_DEPTH_BANKS = (TOTAL_DEPTH + MACRO_DEPTH - 1) / MACRO_DEPTH;
  localparam int NUM_WIDTH_BANKS = (TOTAL_WIDTH + MACRO_WIDTH - 1) / MACRO_WIDTH;
  localparam int ALLOCATED_WIDTH = NUM_WIDTH_BANKS * MACRO_WIDTH;

  localparam int MACRO_ADDR_W    = $clog2(MACRO_DEPTH);
  localparam int BANK_ADDR_W     = (NUM_DEPTH_BANKS > 1) ? $clog2(NUM_DEPTH_BANKS) : 1;

  // Pad write_data and byte_enable to full macro-column boundaries so all
  // column part-selects stay strictly within vector bounds.
  logic [ALLOCATED_WIDTH-1:0]   padded_write_data;
  logic [2*NUM_WIDTH_BANKS-1:0] padded_byte_enable;
  assign padded_write_data  = ALLOCATED_WIDTH'(write_data);
  assign padded_byte_enable = (2*NUM_WIDTH_BANKS)'(byte_enable);  

  // --------------------------------------------------------------------------
  // Internal Signals & Registers
  // --------------------------------------------------------------------------
  logic [NUM_DEPTH_BANKS-1:0] depth_bank_sel;
  logic [BANK_ADDR_W-1:0]     bank_addr;
  logic [BANK_ADDR_W-1:0]     bank_addr_q;
  logic [$clog2(TOTAL_DEPTH)-1:0] addr_q;
  logic [MACRO_ADDR_W-1:0]    local_addr;
  logic [BANK_ADDR_W-1:0]     buf_bank_addr;

  // Store Buffer Registers (for RMW operations)
  logic                            buf_valid;
  logic [$clog2(TOTAL_DEPTH)-1:0]  buf_addr;
  logic [ALLOCATED_WIDTH-1:0]      buf_data;
  logic [2*NUM_WIDTH_BANKS-1:0]    buf_mask;

  // Macro I/O Grids
  logic [MACRO_WIDTH-1:0] macro_wd      [0:NUM_DEPTH_BANKS-1][0:NUM_WIDTH_BANKS-1];
  logic [MACRO_WIDTH-1:0] macro_dout    [0:NUM_DEPTH_BANKS-1][0:NUM_WIDTH_BANKS-1];
  logic                   macro_read_en [0:NUM_DEPTH_BANKS-1][0:NUM_WIDTH_BANKS-1];
  logic                   macro_write_en[0:NUM_DEPTH_BANKS-1][0:NUM_WIDTH_BANKS-1];

  logic [ALLOCATED_WIDTH-1:0] raw_sram_dout;
  logic [ALLOCATED_WIDTH-1:0] forwarded_dout;

  // --------------------------------------------------------------------------
  // Address Slicing
  // --------------------------------------------------------------------------
  assign local_addr = MACRO_ADDR_W'(address);

  generate
    if (NUM_DEPTH_BANKS > 1) begin : gen_bank_split
      assign bank_addr = address[MACRO_ADDR_W + BANK_ADDR_W - 1 : MACRO_ADDR_W];
      assign buf_bank_addr = buf_addr[MACRO_ADDR_W + BANK_ADDR_W - 1 : MACRO_ADDR_W];
    end else begin : gen_single_bank
      assign bank_addr = 1'b0;
      assign buf_bank_addr = 1'b0;  
    end
  endgenerate

  // --------------------------------------------------------------------------
  // Partial Byte Detection & RMW Control Logic
  // --------------------------------------------------------------------------
  logic req_is_partial_write;

  always_comb begin
    req_is_partial_write = 1'b0;
    if (BYTE_WRITE_ENABLE && bank_en && write_en) begin
      for (int w = 0; w < NUM_WIDTH_BANKS; w++) begin
        // Check if any 16-bit macro receives partial byte mask (2'b01 or 2'b10)
        logic [1:0] col_mask = padded_byte_enable[2*w +: 2];
        if (col_mask == 2'b01 || col_mask == 2'b10) begin
          req_is_partial_write = 1'b1;
        end
      end
    end
  end

  // Pipeline Stall Generation:
  // Purely register-driven stall (breaks combinational loop through CacheEn / Hazard Unit).
  // Asserts for strictly 1 cycle whenever a partial byte-write RMW flush is in progress.
  assign stall = BYTE_WRITE_ENABLE && buf_valid;

  // Store Buffer State Register
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      buf_valid <= 1'b0;
      buf_addr  <= '0;
      buf_data  <= '0;
      buf_mask  <= '0;
    end else begin
      if (buf_valid) begin
        // Buffer flushed on the second cycle of RMW
        buf_valid <= 1'b0;
      end else if (req_is_partial_write && !stall) begin
        // Capture new partial write request
        buf_valid <= 1'b1;
        buf_addr  <= address;
        buf_data  <= padded_write_data;
        buf_mask  <= padded_byte_enable;
      end
    end
  end

  // Address and Bank Register for Read MUX
  always_ff @(posedge clk) begin
    if (bank_en && read_en && !stall) begin
      bank_addr_q <= bank_addr;
      addr_q      <= address;
    end
  end

  // --------------------------------------------------------------------------
  // Bank Select & Macro Command Control
  // --------------------------------------------------------------------------
  always_comb begin
    for (int d = 0; d < NUM_DEPTH_BANKS; d++) begin
      depth_bank_sel[d] = bank_en && (bank_addr == d[BANK_ADDR_W-1:0]);
    end
  end

  genvar d, w;
  generate
    for (d = 0; d < NUM_DEPTH_BANKS; d++) begin : gen_depth
      for (w = 0; w < NUM_WIDTH_BANKS; w++) begin : gen_width

        always_comb begin
          logic [1:0] col_mask;
          if (BYTE_WRITE_ENABLE)
            col_mask = padded_byte_enable[2*w +: 2];
          else
            col_mask = 2'b11;

          macro_read_en[d][w]  = 1'b0;
          macro_write_en[d][w] = 1'b0;
          macro_wd[d][w]       = '0;

          if (buf_valid) begin
            // ----------------------------------------------------------------
            // RMW Cycle 2: Flush Buffer (Write Merged Byte Data to Macro)
            // ----------------------------------------------------------------
            if (d[BANK_ADDR_W-1:0] == buf_bank_addr) begin
              macro_write_en[d][w] = 1'b1;
              
              // Merge old read word with buffered write byte
              for (int b = 0; b < 2; b++) begin
                if (buf_mask[2*w + b]) begin
                  macro_wd[d][w][8*b +: 8] = buf_data[(2*w + b)*8 +: 8];
                end else begin
                  macro_wd[d][w][8*b +: 8] = macro_dout[d][w][8*b +: 8];
                end
              end
            end

          end else if (!stall && depth_bank_sel[d]) begin
            // ----------------------------------------------------------------
            // Normal Operation Cycle (or RMW Cycle 1 Read Target)
            // ----------------------------------------------------------------
            if (write_en) begin
              if (req_is_partial_write) begin
                // Trigger READ on Cycle 1 of RMW sequence
                macro_read_en[d][w] = 1'b1;
              end else if (col_mask != 2'b00) begin
                // Full aligned 16-bit write
                macro_write_en[d][w] = 1'b1;
                macro_wd[d][w]       = padded_write_data[w*MACRO_WIDTH +: MACRO_WIDTH];
              end
            end else if (read_en) begin
              macro_read_en[d][w] = 1'b1;
            end
          end
        end

        // Dispatch Hard Macro Instance
        sram_macro_dispatch #(
          .MACRO_DEPTH(MACRO_DEPTH),
          .MACRO_WIDTH(MACRO_WIDTH)
        ) u_macro (
          .clk     (clk),
          .ADDRESS (buf_valid ? MACRO_ADDR_W'(buf_addr) : local_addr),
          .wd      (macro_wd[d][w]),
          .banksel (buf_valid ? (d[BANK_ADDR_W-1:0] == buf_bank_addr) : depth_bank_sel[d]),
          .read    (macro_read_en[d][w]),
          .write   (macro_write_en[d][w]),
          .dataout (macro_dout[d][w])
        );

      end
    end
  endgenerate

  // --------------------------------------------------------------------------
  // Read Data MUX & Store Buffer Read-Forwarding
  // --------------------------------------------------------------------------
  genvar col;
  generate
    for (col = 0; col < NUM_WIDTH_BANKS; col++) begin : gen_raw_dout
      assign raw_sram_dout[col*MACRO_WIDTH +: MACRO_WIDTH] = macro_dout[bank_addr_q][col];
    end
  endgenerate

  // Read Forwarding Output Mapping
  always_comb begin
    forwarded_dout = raw_sram_dout;
    
    if (BYTE_WRITE_ENABLE && buf_valid && (addr_q == buf_addr)) begin
      // Substitute buffered bytes into read output if address matches
      for (int b = 0; b < 2*NUM_WIDTH_BANKS; b++) begin
        if (buf_mask[b]) begin
          forwarded_dout[8*b +: 8] = buf_data[8*b +: 8];
        end
      end
    end
  end

  assign dataout = forwarded_dout[TOTAL_WIDTH-1:0];

endmodule