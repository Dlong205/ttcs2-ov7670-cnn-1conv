# PL-only OV7670 preview: OV7670 DVP -> BRAM 320x240 -> 640x480 HDMI.
# No PS software, no DDR, no USB/UVC.
set here [file normalize [file dirname [info script]]]
set root [file normalize [file join $here ../..]]
set rtl  [file join $root rtl]
set vendor [file join $root vendor]
set out  [file join $here out_ov7670]
file mkdir $out

create_project -force ov7670_preview [file join $here project_ov7670] -part xc7z020clg400-2
set_property target_language Verilog [current_project]
set_property simulator_language Mixed [current_project]

add_files -norecurse [list \
    [file join $rtl ov7670_preview_top.sv] \
    [file join $rtl ov7670_init_top.sv]]
set_property file_type SystemVerilog [get_files [list \
    [file join $rtl ov7670_preview_top.sv] \
    [file join $rtl ov7670_init_top.sv]]]

foreach name {DVI_Constants.vhd SyncAsync.vhd SyncAsyncReset.vhd ClockGen.vhd OutputSERDES.vhd TMDS_Encoder.vhd rgb2dvi.vhd} {
    add_files -norecurse [file join $vendor $name]
}

add_files -fileset constrs_1 -norecurse [file join $here ov7670_preview.xdc]
set_property verilog_define [list \
    OV7670_EXPORT_DONE \
    OV7670_INIT_FILE=\"[file join $rtl ov7670_vga_yuv422.mem]\" \
] [current_fileset]
set_property top ov7670_preview_top [current_fileset]
update_compile_order -fileset sources_1

launch_runs impl_1 -to_step write_bitstream -jobs 6
wait_on_run impl_1
if {[get_property STATUS [get_runs impl_1]] ne "write_bitstream Complete!" &&
    [get_property PROGRESS [get_runs impl_1]] ne "100%"} {
    error "Build failed: [get_property STATUS [get_runs impl_1]]"
}
open_run impl_1
report_utilization -file [file join $out ov7670_utilization.rpt]
report_timing_summary -delay_type max -file [file join $out ov7670_timing.rpt]
puts "BITSTREAM: [file normalize [file join $here project_ov7670 ov7670_preview.runs impl_1 ov7670_preview_top.bit]]"
exit
