# Run the B3 bare-metal test over JTAG.
# Usage:
#   xsct hw/vitis/run_b3_jtag.tcl
#
# Assumes the board is in JTAG boot mode (MIO4=0, MIO5=0) and the
# bitstream/ELF below were built from the current design.

set here [file normalize [file dirname [info script]]]
set root [file normalize [file join $here ../..]]
set bit  [file join $root artifacts ttcs2_b3_system_wrapper.bit]
set elf  [file join $root artifacts ttcs2_b3_test.elf]
set psinit [file join $root hw vivado project ttcs2_b3.srcs sources_1 bd system ip system_processing_system7_0_0 ps7_init.tcl]

foreach f [list $bit $elf $psinit] {
    if {![file exists $f]} {
        error "Missing required file: $f"
    }
}

puts "=== connect ==="
connect
puts [targets]

puts "=== reset PS and stop before boot ==="
targets -set -filter {name =~ "APU*"}
rst -system
after 100
stop

puts "=== initialize PS (UART0 on MIO14/15) ==="
source $psinit
ps7_init
ps7_post_config

puts "=== program PL ==="
targets -set -filter {name =~ "xc7z020"}
fpga -file $bit

puts "=== download B3 ELF ==="
targets -set -filter {name =~ "ARM Cortex-A9 MPCore #0"}
rst -processor
dow $elf

puts "=== run B3 ==="
con
after 15000
puts "=== B3 left running; check UART 115200 ==="
exit
