# Builds board_top, the 150 MHz version. Run by "make bitstream-150", from build/fpga_150, where
# program.mem and data.mem are. 150 MHz is close to the limit, so only some placements meet timing.
# These settings do. See docs/results/fmax.md.
set_param general.maxThreads 2
read_verilog -sv ../../rtl/common/rv32i_pkg.sv
read_verilog -sv [glob ../../rtl/{if,id,ex,mem,wb,core,fpga}/*.sv]
read_xdc ../../fpga/nexys_a7.xdc
synth_design -top board_top -part xc7a100tcsg324-1
opt_design

# Vivado stops improving a path once it meets the target. So until the design is placed, the clock
# period is 0.4 ns shorter (160 MHz), and the real clock is back before routing
set_clock_uncertainty -setup 0.4 [get_clocks clk_mmcm]
place_design -directive Explore
phys_opt_design -directive AggressiveExplore
set_clock_uncertainty -setup 0 [get_clocks clk_mmcm]

route_design -directive AggressiveExplore
phys_opt_design -directive AggressiveExplore
report_utilization -hierarchical -file utilization.rpt
report_timing_summary -max_paths 10 -file timing.rpt
report_drc -file drc.rpt
set slack [get_property SLACK [get_timing_paths -setup]]
set hold [get_property SLACK [get_timing_paths -hold]]
puts "RESULT 150 MHz: setup slack $slack ns, hold slack $hold ns"
if {$slack < 0 || $hold < 0} { puts "TIMING FAILED, no bitstream written"; exit 1 }
write_bitstream -force cpu_150.bit
