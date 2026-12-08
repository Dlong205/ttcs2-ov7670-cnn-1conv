# Program the PL-only OV7670 -> Conv 3x3 bitstream over JTAG.
set here [file normalize [file dirname [info script]]]
set bit  [file join $here project_ov7670_conv ov7670_conv.runs impl_1 ov7670_conv_top.bit]
if {![file exists $bit]} {
    error "Missing bitstream: $bit"
}
connect
puts [targets]
targets -set -filter {name =~ "xc7z020"}
fpga -file $bit
puts "PROGRAMMED: $bit"
exit
