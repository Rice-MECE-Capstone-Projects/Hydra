// Reference model of the cache and memory. Checks every transaction from the
// monitor and samples functional coverage for the ones that pass.
class cpu_scoreboard extends uvm_component;
  `uvm_component_utils(cpu_scoreboard)
  uvm_analysis_imp #(cpu_sequence_item, cpu_scoreboard) imp;

  typedef enum bit [1:0] {READ_HIT, READ_MISS, WRITE_HIT, WRITE_MISS} path_t;
  typedef enum bit [1:0] {HIT, COLD, CONFLICT} lookup_t;

  // Expected state: backing memory plus each cache line's data, tag and valid bit.
  logic [31:0] memory [4096];
  logic [31:0] line_data [64][8];
  bit [20:0] tags [64];
  bit valid [64];
  int unsigned completed;

  // Functional coverage: access path, word offset, set, tag, and lookup result.
  covergroup cg with function sample(path_t path, lookup_t lookup,
                                      bit we, int offset, int index, int tag_id);
    option.per_instance = 1;
    access_path: coverpoint path;
    word_offset: coverpoint offset { bins words[] = {[0:7]}; }
    cache_index: coverpoint index { bins sets[] = {[0:63]}; }
    memory_tag: coverpoint tag_id { bins tags[] = {[0:7]}; }
    lookup_kind: coverpoint lookup;
    direction: coverpoint we;
    path_by_offset: cross access_path, word_offset;
    direction_by_lookup: cross direction, lookup_kind;
  endgroup

  function new(string name="cpu_scoreboard", uvm_component parent=null);
    super.new(name, parent);
    imp = new("imp", this);
    cg = new;
  endfunction

  function void build_phase(uvm_phase phase);
    string image;
    super.build_phase(phase);
    // Start from the same memory image that dataMem.v loads.
    image = "memory_dump.hex";
    $readmemh(image, memory);
    foreach (memory[i])
      if ($isunknown(memory[i]))
        `uvm_fatal("MEM_IMAGE", $sformatf("Missing/unknown word %0d in %s", i, image))
  endfunction

  function void write(cpu_sequence_item tr);
    int index, offset, word_idx, base_word;
    bit [20:0] tag_id;
    bit correct;
    path_t path;
    lookup_t lookup;
    logic [31:0] exp;

    if (tr.addr > 'h3ffc || tr.addr[1:0] != 0 || tr.be != 'hf) begin
      `uvm_error("SCB", $sformatf("Unsupported access addr=%08h be=%h", tr.addr, tr.be))
      return;
    end

    // Split the address and look it up in the model cache.
    index = tr.addr[10:5];
    offset = tr.addr[4:2];
    tag_id = tr.addr[31:11];
    word_idx = tr.addr >> 2;
    base_word = word_idx - offset;
    lookup = !valid[index] ? COLD : (tags[index] == tag_id ? HIT : CONFLICT);
    correct = 1;

    if (tr.we) begin
      // Write-through: exactly one memory write; update the cache only on a hit.
      path = lookup == HIT ? WRITE_HIT : WRITE_MISS;
      if (tr.read_addrs.size() != 0 || tr.write_addrs.size() != 1 ||
          tr.write_addrs[0] !== tr.addr || tr.write_data[0] !== tr.wdata) begin
        `uvm_error("WRITE_THROUGH", $sformatf("Expected exactly one word write at %08h", tr.addr))
        correct = 0;
      end
      memory[word_idx] = tr.wdata;
      if (lookup == HIT)
        line_data[index][offset] = tr.wdata;
    end else begin
      // Read: no memory traffic on a hit, 8 in-order word reads on a miss.
      path = lookup == HIT ? READ_HIT : READ_MISS;
      if (tr.write_addrs.size() != 0 || tr.read_addrs.size() != (lookup == HIT ? 0 : 8)) begin
        `uvm_error("REFILL", $sformatf("Unexpected memory beat count at %08h: reads=%0d writes=%0d",
                  tr.addr, tr.read_addrs.size(), tr.write_addrs.size()))
        correct = 0;
      end
      foreach (tr.read_addrs[i])
        if (tr.read_addrs[i] !== (base_word + i) * 4) begin
          `uvm_error("REFILL", $sformatf("Out-of-order beat %0d at %08h", i, tr.addr))
          correct = 0;
        end
      // On a miss, refill the model's line from memory.
      if (lookup != HIT) begin
        for (int i = 0; i < 8; i++)
          line_data[index][i] = memory[base_word + i];
        tags[index] = tag_id;
        valid[index] = 1;
      end
      exp = line_data[index][offset];
      if (tr.rdata !== exp) begin
        `uvm_error("READ_DATA", $sformatf("Addr=%08h expected=%08h actual=%08h", tr.addr, exp, tr.rdata))
        correct = 0;
      end
    end
    completed++;
    // Only passing transactions count toward coverage.
    if (correct)
      cg.sample(path, lookup, tr.we, offset, index, tag_id);
  endfunction

  // Called by the closure test, which must reach 100% functional coverage.
  function void check_coverage();
    if (cg.get_inst_coverage() < 100.0)
      `uvm_error("COVERAGE", "Required functional bins are missing; see COVERAGE report and UCDB")
  endfunction

  function void report_phase(uvm_phase phase);
    super.report_phase(phase);
    `uvm_info("COVERAGE", $sformatf({"Completed=%0d Functional=%0.2f%% ",
      "Path x offset=%0.2f%% Direction x lookup=%0.2f%% Index=%0.2f%% Tag=%0.2f%%"},
      completed, cg.get_inst_coverage(), cg.path_by_offset.get_inst_coverage(),
      cg.direction_by_lookup.get_inst_coverage(), cg.cache_index.get_inst_coverage(),
      cg.memory_tag.get_inst_coverage()), UVM_NONE)
  endfunction
endclass
