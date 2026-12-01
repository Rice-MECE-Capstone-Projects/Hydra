# tcl script to synthesize wally with hydra.


# file to contain the hydra synthesis stuff
proc find_sv_files {dir} {
    set sv_files [glob -nocomplain -directory $dir -type f *.sv]

    foreach subdir [glob -nocomplain -directory $dir -type d *] {
        lappend sv_files {*}[find_sv_files $subdir]
    }

    return $sv_files
}


# add name, and the part we'll use of course.
set top_name "wallypipelinedsoc"
set target_part "xcvu095-ffva2104-2-e"
# TODO: change the part, look at the board the GIM uses, as that's the one we'll use, too.
# it's in wireless from what i've been told, i just need to get to the lab on thursday.

# add the pkg files to synthesis.
read_verilog -sv  ../src/wally_cfg_pkg.sv
# and addd the sources for wally, as well.
# this will include the genned files from hydra
#read_verilog -sv  [glob ../wally/src/*sv]
#read_verilog -sv  [glob ../wally/src/**/*.sv]
#read_verilog -sv  [glob ../wally/src/generic/**/*.sv]
# after that, get config.
set header_files [list                              \
    "../wally/config/rv32gc/config.vh"              \
    "../wally/config/rv32gc/coverage.svh"           \
    "../wally/config/shared/BranchPredictorType.vh" \
    "../wally/config/shared/config-shared.vh"
]
set wally_files [find_sv_files "../wally/src/"]
add_files -norecurse $wally_files

add_files -norecurse $header_files

#foreach file $header_files {
#    set_property -dict { file_type {Verilog Header} is_global_include 1 } [get_files $header_files]
#}

# reorder for compilation
reorder_files -fileset sources_1 -front [get_files wally_cfg_pkg.sv]
reorder_files -fileset sources_1 -front [get_files 0_pkg.sv]
reorder_files -fileset sources_1 -front [get_files cvw.sv]
reorder_files -fileset sources_1 -front [get_files parameter-defs.vh]
reorder_files -fileset sources_1 -front [get_files config.vh]
reorder_files -fileset sources_1 -front [get_files config-shared.vh]
reorder_files -fileset sources_1 -front [get_files BranchPredictorType.vh]
reorder_files -fileset sources_1 -front [get_files coverage.svh]


# 3 things,
# parameters defs may need to be changed to explicitly include config.vh.
# and, for hydras pkg and config.vh, you will need to disable the SRAM flags for both respectively.
# if too many bram cells are being used, lowering the memory size is possible through config,
# notably the physical memory segment. memory by default has a range up to 64'h007FFFFF; which can be resized

# add constraings
# TODO, make wally constraints for the zedboard.
# read_xdc ../constraints/wally_constraints.xdc

# synthesize the design.
synth_design -top $top_name -part $target_part

# run opt, place, etc.
#opt_design
#place_design
#route_design

# do the reports
#report_timing_summary -file report_timing.txt
#report_utilization -file report_utilization.txt
#report_power -file report_power.txt
