// Random sequence: each access is a random read or write; the address is a new
// random word 40% of the time, otherwise the previous address is reused.
class cpu_sequence extends uvm_sequence #(cpu_sequence_item);
  `uvm_object_utils(cpu_sequence)

  int unsigned count = 500;
  int unsigned issued;

  function new(string name="cpu_sequence");
    super.new(name);
  endfunction

  // Send one aligned full-word read (we=0) or write (we=1).
  task access_word(bit [31:0] addr, bit we, bit [31:0] data = 0);
    cpu_sequence_item req = cpu_sequence_item::type_id::create("req");
    start_item(req);
    req.addr = addr;
    req.we = we;
    req.wdata = data;
    req.be = 4'hf;
    issued++;
    finish_item(req);
  endtask

  task body();
    bit [31:0] addr;
    for (int i = 0; i < count; i++) begin
      if (i == 0 || $urandom_range(0, 99) < 40)
        addr = $urandom_range(0, 4095) * 4;
      access_word(addr, $urandom_range(0, 1), $urandom);
    end
  endtask
endclass

// Directed sequence that reaches every coverage bin.
class cpu_closure_sequence extends cpu_sequence;
  `uvm_object_utils(cpu_closure_sequence)

  function new(string name="cpu_closure_sequence");
    super.new(name);
  endfunction

  task body();
    bit [31:0] addr, alias_addr;
    // For each word offset: walk through hit, cold miss and conflict miss cases.
    for (int offset = 0; offset < 8; offset++) begin
      addr = offset * 32 + offset * 4;
      alias_addr = addr + 'h800;
      access_word(addr, 1, 32'h12340000 + offset); // cold write miss
      access_word(addr, 0);                       // cold read miss
      access_word(addr, 0);                       // read hit
      access_word(addr, 1, 32'hfedc0000 + offset); // write hit
      access_word(addr, 0);                       // check cached update
      access_word(alias_addr, 1, 0);              // conflict write miss
      access_word(addr, 0);                       // old line remains resident
      access_word(alias_addr, 0);                 // conflict read refill
      access_word(addr, 0);                       // refetch persisted write
    end
    // Touch every index and every backing-memory tag, including 0x3ffc.
    for (int index = 0; index < 64; index++)
      access_word((index % 8) * 'h800 + index * 32 + (index % 8) * 4, 0);
  endtask
endclass
