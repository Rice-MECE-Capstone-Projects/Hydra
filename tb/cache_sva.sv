// Assertions on the CPU side and the memory side of the cache.
// Failures are reported as UVM errors, so they fail the test.
module cache_sva(cpu_if vif);
  import uvm_pkg::*;
  `include "uvm_macros.svh"

  default clocking cb @(posedge vif.clk); endclocking
  default disable iff (vif.reset);

  // ---------------- CPU handshake ----------------
  // A request is complete when it is granted and the cache is not stalling.
  sequence complete_request;
    vif.data_req && vif.data_gnt && !vif.cpu_stall;
  endsequence

  a_hold_request: assert property (
    vif.data_req && !vif.data_gnt |=> vif.data_req &&
      $stable({vif.cpu_addr, vif.cpu_wdata, vif.data_we, vif.data_be}))
    else `uvm_error("SVA_HOLD", "CPU request changed while pending")

  a_completion: assert property (
    $rose(vif.data_req) |-> ##[0:31] complete_request)
    else `uvm_error("SVA_LIVENESS", "No CPU completion within 32 cycles")

  a_grant: assert property (
    vif.data_gnt |-> vif.data_req && !vif.cpu_stall &&
                    (vif.data_rvalid == !vif.data_we))
    else `uvm_error("SVA_GRANT", "Invalid CPU completion")

  a_read_valid: assert property (
    vif.data_rvalid |-> vif.data_gnt && !$isunknown(vif.cpu_rdata))
    else `uvm_error("SVA_RVALID", "Read data is unknown or lacks a grant")

  a_request_format: assert property (
    vif.data_req |-> vif.cpu_addr[1:0] == 0 && vif.data_be == 4'hf)
    else `uvm_error("SVA_FORMAT", "Expected aligned full-word request")

  // ---------------- Memory protocol ----------------
  a_cache_memory_exclusive: assert property (!(vif.mem_read && vif.mem_write))
    else `uvm_error("SVA_CACHE_MEM", "Simultaneous cache memory read/write")

  a_word_bus_exclusive: assert property (!(vif.mem_bus_read && vif.mem_bus_write))
    else `uvm_error("SVA_WORD_BUS", "Simultaneous word memory read/write")

  a_word_bus_owner: assert property (
    (vif.mem_bus_read || vif.mem_bus_write) |-> vif.data_req)
    else `uvm_error("SVA_WORD_BUS_OWNER", "Word bus transfer without a CPU request")

  a_refill_aligned: assert property (vif.mem_read |-> vif.mem_addr_block[4:0] == 0)
    else `uvm_error("SVA_REFILL_ALIGN", "Refill address is not line-aligned")

  a_refill_context: assert property (
    vif.mem_read && !vif.mem_ready |=> vif.mem_read && $stable(vif.mem_addr_block))
    else `uvm_error("SVA_REFILL_HOLD", "Refill changed before memory completion")

  a_write_context: assert property (
    vif.mem_write && !vif.mem_ready |=> vif.mem_write &&
      $stable({vif.mem_addr, vif.miss_mem_wdata}))
    else `uvm_error("SVA_WRITE_HOLD", "Write changed before memory completion")

  a_mem_ready: assert property (vif.mem_ready |-> (vif.mem_read || vif.mem_write))
    else `uvm_error("SVA_MEM_READY", "Memory completion lacks a cache request")

  // ---------------- Covers: each main path is exercised ----------------
  c_read_hit: cover property (
    vif.data_req && vif.data_gnt && vif.data_rvalid && !vif.mem_read);
  c_refill: cover property (
    ($rose(vif.data_req) && vif.mem_read) ##[1:31]
      (vif.mem_ready && vif.data_gnt && vif.data_rvalid));
  c_write_through: cover property (
    ($rose(vif.data_req) && vif.mem_write) ##[1:31]
      (vif.mem_ready && vif.data_gnt && vif.data_we));
endmodule
