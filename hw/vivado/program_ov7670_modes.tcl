# Program the PL-only OV7670 4-filter / view-mode bitstream over JTAG.
set here [file normalize [file dirname [info script]]]
set bit  [file join $here project_ov7670_modes ov7670_modes.runs impl_1 ov7670_modes_top.bit]
if {![file exists $bit]} {
    error "Missing bitstream: $bit"
}
connect
puts [targets]
targets -set -filter {name =~ "xc7z020"}
fpga -file $bit
puts "PROGRAMMED: $bit"
exit
