# Program the PL-only OV7670 preview bitstream over JTAG.
# Board boot mode: 00 (JTAG). No Linux/SD/UVC needed.
set here [file normalize [file dirname [info script]]]
set root [file normalize [file join $here ../..]]
set bit  [file join $here project_ov7670 ov7670_preview.runs impl_1 ov7670_preview_top.bit]
if {![file exists $bit]} {
    error "Missing bitstream: $bit"
}
connect
puts [targets]
targets -set -filter {name =~ "xc7z020"}
fpga -file $bit
puts "PROGRAMMED: $bit"
exit
