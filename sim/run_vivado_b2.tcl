set rtl_files [list \
    rtl/line_buffer.sv \
    rtl/window_3x3.sv \
    rtl/mac_3x3.sv \
    rtl/post_process.sv \
    rtl/conv_top.sv]

read_verilog -sv $rtl_files
read_xdc sim/b2_50mhz.xdc
synth_design -top conv_top -part xc7z020clg400-2
report_utilization -file sim/reports/b2_utilization_synth.rpt
report_timing_summary -delay_type max -file sim/reports/b2_timing_synth.rpt

opt_design
place_design
phys_opt_design
route_design
report_utilization -file sim/reports/b2_utilization_routed.rpt
report_timing_summary -delay_type max -file sim/reports/b2_timing_routed.rpt
write_checkpoint -force sim/reports/b2_routed.dcp
exit
