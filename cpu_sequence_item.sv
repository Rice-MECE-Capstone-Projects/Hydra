// One CPU access, plus what the monitor observed for it.
class cpu_sequence_item extends uvm_sequence_item;
  `uvm_object_utils(cpu_sequence_item)

  // Request from the CPU
  rand bit [31:0] addr, wdata;
  rand bit we;
  rand bit [3:0] be;
  // Response and memory traffic, filled in by the monitor
  logic [31:0] rdata;
  logic [31:0] read_addrs[$], write_addrs[$], write_data[$];

  // Aligned full-word accesses within the 16 KB memory image
  constraint supported_access {
    addr inside {[32'h0 : 32'h3ffc]};
    addr[1:0] == 0;
    be == 4'hf;
  }

  function new(string name="cpu_sequence_item");
    super.new(name);
  endfunction
endclass
