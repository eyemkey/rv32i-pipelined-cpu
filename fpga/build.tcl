# Builds the bitstream. Run by "make bitstream", from build/fpga, where program.mem and data.mem are.
read_verilog -sv ../../rtl/common/rv32i_pkg.sv
read_verilog -sv [glob ../../rtl/{if,id,ex,mem,wb,core,fpga}/*.sv]
read_xdc ../../fpga/nexys_a7.xdc
synth_design -top fpga_top -part xc7a100tcsg324-1
opt_design
place_design -directive ExtraTimingOpt
phys_opt_design -directive AggressiveExplore
route_design -directive AggressiveExplore
phys_opt_design -directive AggressiveExplore
report_utilization -hierarchical -file utilization.rpt
report_timing_summary -max_paths 10 -file timing.rpt
report_drc -file drc.rpt
set slack [get_property SLACK [get_timing_paths -setup]]
set hold [get_property SLACK [get_timing_paths -hold]]
puts "RESULT setup slack $slack ns, hold slack $hold ns"
if {$slack < 0 || $hold < 0} { puts "TIMING FAILED, no bitstream written"; exit 1 }
write_bitstream -force hello.bit
