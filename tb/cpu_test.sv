// Random test: runs cpu_sequence and checks every request completed.
class cpu_test extends uvm_test;
  `uvm_component_utils(cpu_test)
  cpu_env env;

  function new(string name="cpu_test", uvm_component parent=null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    env = cpu_env::type_id::create("env", this);
  endfunction

  virtual function cpu_sequence make_sequence();
    return cpu_sequence::type_id::create("seq");
  endfunction

  task run_phase(uvm_phase phase);
    cpu_sequence seq = make_sequence();
    phase.raise_objection(this);
    seq.start(env.agent.sequencer);
    if (seq.issued == 0 || env.scoreboard.completed != seq.issued)
      `uvm_error("TEST", $sformatf("Issued %0d requests; monitored %0d completions",
                                  seq.issued, env.scoreboard.completed))
    phase.drop_objection(this);
  endtask
endclass

// Directed closure test: runs cpu_closure_sequence and requires 100% coverage.
class cpu_closure_test extends cpu_test;
  `uvm_component_utils(cpu_closure_test)

  function new(string name="cpu_closure_test", uvm_component parent=null);
    super.new(name, parent);
  endfunction

  virtual function cpu_sequence make_sequence();
    return cpu_closure_sequence::type_id::create("seq");
  endfunction

  function void check_phase(uvm_phase phase);
    super.check_phase(phase);
    env.scoreboard.check_coverage();
  endfunction
endclass
