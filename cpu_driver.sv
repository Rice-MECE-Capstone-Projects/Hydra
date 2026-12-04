// Drives one CPU request at a time and waits until the cache completes it.
class cpu_driver extends uvm_driver #(cpu_sequence_item);
  `uvm_component_utils(cpu_driver)
  virtual cpu_if.DRIVER vif;

  function new(string name="cpu_driver", uvm_component parent=null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual cpu_if.DRIVER)::get(this, "", "vif", vif))
      `uvm_fatal("DRV", "No vif found")
  endfunction

  task run_phase(uvm_phase phase);
    cpu_sequence_item req;
    // Idle the bus and wait for reset to finish.
    @(vif.drv_cb);
    vif.drv_cb.data_req <= 0;
    vif.drv_cb.cpu_addr <= 0;
    vif.drv_cb.cpu_wdata <= 0;
    vif.drv_cb.data_we <= 0;
    vif.drv_cb.data_be <= 0;
    do @(vif.drv_cb); while (vif.drv_cb.reset !== 0);

    forever begin
      seq_item_port.get_next_item(req);
      // Present the request and hold it until it is granted.
      @(vif.drv_cb);
      vif.drv_cb.data_req <= 1;
      vif.drv_cb.cpu_addr <= req.addr;
      vif.drv_cb.cpu_wdata <= req.wdata;
      vif.drv_cb.data_we <= req.we;
      vif.drv_cb.data_be <= req.be;

      // Done when granted (reads also need rvalid); give up after 32 cycles.
      for (int cycles = 0; ; cycles++) begin
        @(vif.drv_cb);
        if (vif.drv_cb.data_gnt && !vif.drv_cb.cpu_stall &&
            (req.we || vif.drv_cb.data_rvalid))
          break;
        if (cycles == 31)
          `uvm_fatal("DRV", $sformatf("Completion timeout at %08h", req.addr))
      end
      vif.drv_cb.data_req <= 0;
      vif.drv_cb.data_we <= 0;
      // Let the monitor publish the completion before the sequence can end.
      @(vif.drv_cb);
      seq_item_port.item_done();
    end
  endtask
endclass
