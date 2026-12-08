# Program the PL-only Conv+Maxpool checksum test.
set here [file normalize [file dirname [info script]]]
set bit  [file join $here project_ov7670_checksum ov7670_checksum.runs impl_1 ov7670_checksum_top.bit]
if {![file exists $bit]} {
    error "Missing bitstream: $bit"
}
connect
puts [targets]
targets -set -filter {name =~ "xc7z020"}
fpga -file $bit
puts "PROGRAMMED: $bit"
exit
