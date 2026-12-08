# Create and build a Vitis standalone app from the Vivado hardware platform.
set here [file normalize [file dirname [info script]]]
set xsa [file join $here ../vivado/out/ttcs2_b3_hw.xsa]
set workspace [file join $here workspace]
set source_dir [file join $here src]

if {![file exists $xsa]} {
    error "Hardware platform is missing: $xsa"
}
file mkdir $workspace
exec python3 [file join $here generate_camera_header.py]
setws -switch $workspace

platform create -name ttcs2_b3_platform -hw $xsa -proc ps7_cortexa9_0 -os standalone
platform generate

app create -name ttcs2_b3_test -platform ttcs2_b3_platform -domain standalone_domain -template {Empty Application}
file copy -force [file join $source_dir main.c] [file join $workspace ttcs2_b3_test src main.c]
file copy -force [file join $source_dir camera_frame.h] [file join $workspace ttcs2_b3_test src camera_frame.h]
app build -name ttcs2_b3_test
puts "B3 application ELF: [file join $workspace ttcs2_b3_test Debug ttcs2_b3_test.elf]"
