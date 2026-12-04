// Connects the testbench to the cache: CPU-side signals, cache-to-bridge
// signals, and the word bus between the bridge and memory.
interface cpu_if(input logic clk, reset);

  // ===== CPU side =====
  logic [31:0] cpu_addr;
  logic [31:0] cpu_wdata;
  logic        data_req;
  logic        data_we;
  logic [3:0]  data_be;

  logic [31:0] cpu_rdata;
  logic        data_rvalid;
  logic        data_gnt;
  logic        cpu_stall;
  
  // ===== Memory side =====
  logic [31:0] mem_addr_block;
  logic [31:0] mem_addr;
  logic        mem_read;
  logic        mem_write;
  logic [255:0] mem_wdata_block;
  logic [31:0] miss_mem_wdata;
  
  logic [255:0] mem_rdata_array;
  logic         mem_ready;
  // Word bus between the bridge and memory
  logic [31:0] mem_bus_addr, mem_bus_wdata;
  logic mem_bus_read, mem_bus_write;

  // Driver drives CPU requests and samples the cache's responses.
  clocking drv_cb @(posedge clk);
    default input #1 output #1;

    output cpu_addr, cpu_wdata, data_req, data_we, data_be;
    input  cpu_rdata, data_rvalid, data_gnt, cpu_stall;
    input reset;
  endclocking

  // Monitor only samples: CPU side, cache-to-bridge and word bus.
  clocking mon_cb @(posedge clk);
    default input #1 output #1;
    
    input mem_addr_block, mem_addr, mem_read, mem_write;
    input mem_wdata_block, miss_mem_wdata;
    input mem_rdata_array, mem_ready;

    input cpu_addr, cpu_wdata, data_req, data_we, data_be;
    input cpu_rdata, data_rvalid, data_gnt, cpu_stall;
    input reset, mem_bus_addr, mem_bus_wdata, mem_bus_read, mem_bus_write;
  endclocking
  

  // modport
  modport DRIVER  (clocking drv_cb, input clk);
  modport MONITOR (clocking mon_cb, input clk);

endinterface
