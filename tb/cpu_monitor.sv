// Builds one transaction per CPU request: the request itself, every word-bus
// read/write seen while it is pending, and the read data at the grant.
class cpu_monitor extends uvm_monitor;
  `uvm_component_utils(cpu_monitor)
  virtual cpu_if.MONITOR vif;
  uvm_analysis_port #(cpu_sequence_item) monitor_port;

  function new(string name="cpu_monitor", uvm_component parent=null);
    super.new(name, parent);
    monitor_port = new("monitor_port", this);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual cpu_if.MONITOR)::get(this, "", "vif", vif))
      `uvm_fatal("MON", "No vif found")
  endfunction

  task run_phase(uvm_phase phase);
    cpu_sequence_item tr;
    forever begin
      @(vif.mon_cb);
      if (vif.mon_cb.reset) begin
        tr = null;
        continue;
      end
      if (!vif.mon_cb.data_req)
        continue;
      // First cycle of a new request: record what the CPU asked for.
      if (tr == null) begin
        tr = cpu_sequence_item::type_id::create("tr");
        tr.addr = vif.mon_cb.cpu_addr;
        tr.we = vif.mon_cb.data_we;
        tr.wdata = vif.mon_cb.cpu_wdata;
        tr.be = vif.mon_cb.data_be;
      end
      // Collect memory traffic caused by this request.
      if (vif.mon_cb.mem_bus_read)
        tr.read_addrs.push_back(vif.mon_cb.mem_bus_addr);
      if (vif.mon_cb.mem_bus_write) begin
        tr.write_addrs.push_back(vif.mon_cb.mem_bus_addr);
        tr.write_data.push_back(vif.mon_cb.mem_bus_wdata);
      end
      // Grant ends the request: send it to the scoreboard.
      if (vif.mon_cb.data_gnt) begin
        tr.rdata = vif.mon_cb.cpu_rdata;
        monitor_port.write(tr);
        tr = null;
      end
    end
  endtask
endclass
