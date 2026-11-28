# ASAP7 Flow - genus.tcl
# Created by Matthew Nutt (and Gemini)
set PDK_DIR $env(PDK_DIR)
set_db common_ui true

# Set search paths for LIBs, LEFs, and RTL
set_db init_lib_search_path [list   $PDK_DIR/asap7sc7p5t_28/LIB/CCS/ \
                                    $PDK_DIR/asap7sc7p5t_28/LEF/scaled/ \
                                    $PDK_DIR/asap7sc7p5t_28/techlef_misc/ \
                                    $PDK_DIR/asap7_sram_0p0/generated/LIB/ \
                                    $PDK_DIR/asap7_sram_0p0/generated/LEF/4xLEF/ ]
set_db init_hdl_search_path [list   ../../src/ \
                                    ../../wally/src/ \
                                    ../../wally/config/shared/ \
                                    ../../wally/config/rv32gc/ ]

# Read MMMC
read_mmmc ./mmmc.tcl

# Read LEFs, using the 4x scaled versions
# read_physical will emit a warning about duplicated sites in the cell LEFs - ignore this
# The sites should be identical, and it's still necessary to read all files for other information
# Note that the SRAM cell lef refers to cells with SRAM threshold voltage, not the SRAM LEFs
set cell_lef_list [list asap7_tech_4x_201209.lef \
                        asap7sc7p5t_28_R_4x_220121a.lef \
                        asap7sc7p5t_28_L_4x_220121a.lef \
                        asap7sc7p5t_28_SL_4x_220121a.lef \
                        asap7sc7p5t_28_SRAM_4x_220121a.lef ]
set sram_lef_list [glob -nocomplain -directory "$PDK_DIR/asap7_sram_0p0/generated/LEF/4xLEF/" -type f *]
read_physical -lefs [concat $cell_lef_list $sram_lef_list]

# Read RTL and elaborate
# elaborate hydra_top = synthesize Hydra as a standalone module
# elaborate wallypipelinedcore = synthesize the Wally CPU core
# elaborate wallypipelinedsoc = synthesize the Wally SoC, including the core and Hydra
# In the future, you'll have to commit to one when you develop the constraints.sdc
read_hdl -language sv -f rtl_list.f
elaborate wallypipelinedsoc

# Init design
init_design

# Check constraints
check_timing_intent

# Turn off submodule ungrouping
# Genus wants to optimize across submodule boundaries, but this extends the
# synthesis runtime past the ~3-4 hour limit on CLEAR, and isn't necesssary to
# achieve timing closure at 100 MHz
set_db auto_ungroup none

# Synthesize - first into generic gates, then into library gates, then optimize
syn_generic
syn_map
syn_opt

# Use physical synthesis to get more accurate results for PnR
#set_db physical_aware_mapping true
#syn_generic -physical
#syn_map -physical
#syn_opt -physical

# Write outputs for Innovus - synthesized netlist and SDC constraints
write_hdl > ./out/top_synth.v
write_sdc -view typical_view > ./out/top_synth.sdc

# Generate reports
report_timing > ./rpt/timing.rpt
report_area   > ./rpt/area.rpt
report_power  > ./rpt/power.rpt
