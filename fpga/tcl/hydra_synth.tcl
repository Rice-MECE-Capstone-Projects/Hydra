# file to contain the hydra synthesis stuff
# xc7z020clg484-1 is the zedboard

# add name, and the part we'll use
set top_name "hydra_top_zedboard"
set target_part "xc7z020clg484-1"

# add the source files
read_verilog -sv [glob src/hydra_top_zedboard.sv]
read_verilog -sv [glob ../src/hydra_pkg.sv]
read_verilog -sv [glob ../src/hydra/*.sv]

# add constraings
read_xdc [glob constraints/hydra_constraints.xdc]

# synthesize the design.
synth_design -top $top_name -part $target_part

# run opt, place, etc.
opt_design
place_design
route_design

# do the reports
report_timing_summary -file out/report_timing.txt
report_utilization -file out/report_utilization.txt
report_power -file out/report_power.txt
report_drc -file out/report_drc.txt

write_bitstream out/hydra.bit
