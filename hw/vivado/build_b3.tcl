# Reproducible PS + AXI DMA + Conv AXI-Lite/AXI-Stream design.
# This creates a PL bitstream and XSA; it does not program the board or flash.
set here [file normalize [file dirname [info script]]]
set root [file normalize [file join $here ../..]]
set out [file join $here out]
set ip_repo [file join $here ip_repo]
file mkdir $out

set rtl_files [list \
    [file join $root rtl line_buffer.sv] \
    [file join $root rtl window_3x3.sv] \
    [file join $root rtl mac_3x3.sv] \
    [file join $root rtl post_process.sv] \
    [file join $root rtl conv_top.sv] \
    [file join $root rtl conv_axi.sv]]

# Module references in IP Integrator do not accept SystemVerilog top files in
# Vivado 2020.1, so package the wrapper as a reusable custom IP first.
create_project -force conv_axi_package [file join $here package_project] -part xc7z020clg400-2
add_files -norecurse $rtl_files
set_property file_type SystemVerilog [get_files $rtl_files]
set_property top conv_axi [current_fileset]
update_compile_order -fileset sources_1
ipx::package_project -root_dir $ip_repo -vendor ttcs2.local -library user -taxonomy /UserIP -import_files -set_current true
set core [ipx::current_core]
set_property name conv_axi $core
set_property display_name {TTCS2 Conv2D AXI IP} $core
set_property description {Single Conv2D 3x3 layer with AXI4-Lite configuration and 32-bit packed AXI4-Stream DMA interfaces} $core
set_property version 1.0 $core
ipx::infer_bus_interfaces $core
foreach busif [ipx::get_bus_interfaces -of_objects $core] {
    set bus_name [get_property NAME $busif]
    if {$bus_name in {S_AXI S_AXIS_MM2S M_AXIS_S2MM}} {
        ipx::associate_bus_interfaces -busif $bus_name -clock aclk $core
    }
}
ipx::save_core $core
close_project

create_project -force ttcs2_b3 [file join $here project] -part xc7z020clg400-2
set_property target_language Verilog [current_project]
set_property simulator_language Mixed [current_project]
add_files -norecurse $rtl_files
set_property file_type SystemVerilog [get_files $rtl_files]
add_files -fileset constrs_1 -norecurse [file join $here b3_pluart.xdc]
set_property ip_repo_paths [list $ip_repo] [current_project]
update_ip_catalog
update_compile_order -fileset sources_1

create_bd_design system
set ps [create_bd_cell -type ip -vlnv xilinx.com:ip:processing_system7:5.5 processing_system7_0]
set_property -dict [list \
    CONFIG.PCW_DDR_RAM_HIGHADDR {0x3FFFFFFF} \
    CONFIG.PCW_UIPARAM_DDR_ENABLE {1} \
    CONFIG.PCW_UIPARAM_DDR_MEMORY_TYPE {DDR 3 (Low Voltage)} \
    CONFIG.PCW_UIPARAM_DDR_PARTNO {MT41K256M16 RE-125} \
    CONFIG.PCW_UIPARAM_DDR_BUS_WIDTH {32 Bit} \
    CONFIG.PCW_UIPARAM_DDR_DRAM_WIDTH {16 Bits} \
    CONFIG.PCW_UIPARAM_DDR_DEVICE_CAPACITY {4096 MBits} \
    CONFIG.PCW_UIPARAM_DDR_ROW_ADDR_COUNT {15} \
    CONFIG.PCW_UIPARAM_DDR_COL_ADDR_COUNT {10} \
    CONFIG.PCW_UIPARAM_DDR_FREQ_MHZ {525} \
    CONFIG.PCW_USE_M_AXI_GP0 {1} \
    CONFIG.PCW_USE_S_AXI_HP0 {1} \
    CONFIG.PCW_S_AXI_HP0_DATA_WIDTH {64} \
    CONFIG.PCW_EN_CLK0_PORT {1} \
    CONFIG.PCW_EN_RST0_PORT {1} \
    CONFIG.PCW_EN_UART0 {1} \
    CONFIG.PCW_UART0_PERIPHERAL_ENABLE {1} \
    CONFIG.PCW_UART0_UART0_IO {EMIO} \
    CONFIG.PCW_EN_EMIO_UART0 {1} \
    CONFIG.PCW_UART0_GRP_FULL_ENABLE {0} \
    CONFIG.PCW_UART_PERIPHERAL_CLKSRC {IO PLL} \
    CONFIG.PCW_UART_PERIPHERAL_FREQMHZ {100} \
    CONFIG.PCW_UART0_BAUD_RATE {115200} \
    CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ {50}] $ps
make_bd_intf_pins_external [get_bd_intf_pins $ps/DDR]
make_bd_intf_pins_external [get_bd_intf_pins $ps/FIXED_IO]

# Board Haoyue: the on-board CH340 is wired to PL header W8/W9, not MIO14/15.
# Route PS UART0 through EMIO to those PL pins and constrain them in b3_pluart.xdc.
create_bd_port -dir O -type data uart_txd
create_bd_port -dir I -type data uart_rxd
connect_bd_net [get_bd_pins $ps/UART0_TX] [get_bd_ports uart_txd]
connect_bd_net [get_bd_pins $ps/UART0_RX] [get_bd_ports uart_rxd]

set dma [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_dma:7.1 axi_dma_0]
set_property -dict [list \
    CONFIG.c_include_sg {0} \
    CONFIG.c_m_axi_mm2s_data_width {32} \
    CONFIG.c_m_axi_s2mm_data_width {32} \
    CONFIG.c_m_axis_mm2s_tdata_width {32} \
    CONFIG.c_s_axis_s2mm_tdata_width {32} \
    CONFIG.c_include_mm2s_dre {0} \
    CONFIG.c_include_s2mm_dre {0} \
    CONFIG.c_mm2s_burst_size {16} \
    CONFIG.c_s2mm_burst_size {16}] $dma

set ctrl_ic [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_interconnect:2.1 axi_ctrl_ic]
set_property -dict [list CONFIG.NUM_SI {1} CONFIG.NUM_MI {2}] $ctrl_ic
set data_ic [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_interconnect:2.1 axi_data_ic]
set_property -dict [list CONFIG.NUM_SI {2} CONFIG.NUM_MI {1}] $data_ic
set conv_ip [create_bd_cell -type ip -vlnv ttcs2.local:user:conv_axi:1.0 conv_axi_0]
set_property -dict [list CONFIG.WIDTH {160} CONFIG.HEIGHT {120} CONFIG.K {4}] [get_bd_cells conv_axi_0]

# AXI-Lite control path from the PS GP0 master.
connect_bd_intf_net [get_bd_intf_pins $ps/M_AXI_GP0] [get_bd_intf_pins $ctrl_ic/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins $ctrl_ic/M00_AXI] [get_bd_intf_pins $dma/S_AXI_LITE]
connect_bd_intf_net [get_bd_intf_pins $ctrl_ic/M01_AXI] [get_bd_intf_pins conv_axi_0/S_AXI]

# AXI memory-mapped DMA masters share PS HP0 for DDR access.
connect_bd_intf_net [get_bd_intf_pins $dma/M_AXI_MM2S] [get_bd_intf_pins $data_ic/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins $dma/M_AXI_S2MM] [get_bd_intf_pins $data_ic/S01_AXI]
connect_bd_intf_net [get_bd_intf_pins $data_ic/M00_AXI] [get_bd_intf_pins $ps/S_AXI_HP0]

# 32-bit DMA streams: packed grayscale words in, four-channel feature words out.
connect_bd_intf_net [get_bd_intf_pins $dma/M_AXIS_MM2S] [get_bd_intf_pins conv_axi_0/S_AXIS_MM2S]
connect_bd_intf_net [get_bd_intf_pins conv_axi_0/M_AXIS_S2MM] [get_bd_intf_pins $dma/S_AXIS_S2MM]

# Run the complete PL path directly from PS FCLK0 at 50 MHz.
# This avoids relying on an MMCM lock/reset path just to start the AXI fabric.
foreach pin [list \
    $ps/M_AXI_GP0_ACLK $ps/S_AXI_HP0_ACLK \
    $dma/m_axi_mm2s_aclk $dma/m_axi_s2mm_aclk $dma/s_axi_lite_aclk \
    $ctrl_ic/ACLK $ctrl_ic/S00_ACLK $ctrl_ic/M00_ACLK $ctrl_ic/M01_ACLK \
    $data_ic/ACLK $data_ic/S00_ACLK $data_ic/S01_ACLK $data_ic/M00_ACLK \
    conv_axi_0/aclk] {
    set clock_pin [get_bd_pins -quiet $pin]
    if {[llength $clock_pin] != 0} {
        connect_bd_net [get_bd_pins $ps/FCLK_CLK0] $clock_pin
    }
}
foreach pin [list \
    $dma/axi_resetn conv_axi_0/aresetn \
    $ctrl_ic/ARESETN $ctrl_ic/S00_ARESETN $ctrl_ic/M00_ARESETN $ctrl_ic/M01_ARESETN \
    $data_ic/ARESETN $data_ic/S00_ARESETN $data_ic/S01_ARESETN $data_ic/M00_ARESETN] {
    set reset_pin [get_bd_pins -quiet $pin]
    if {[llength $reset_pin] != 0} {
        connect_bd_net [get_bd_pins $ps/FCLK_RESET0_N] $reset_pin
    }
}

assign_bd_address
validate_bd_design
save_bd_design

set bd_file [get_files [file join $here project ttcs2_b3.srcs sources_1 bd system system.bd]]
set wrapper_files [make_wrapper -files $bd_file -top]
add_files -norecurse $wrapper_files
set_property top system_wrapper [current_fileset]
update_compile_order -fileset sources_1

launch_runs synth_1 -jobs 6
wait_on_run synth_1
if {[get_property STATUS [get_runs synth_1]] ne " synth_design Complete!" &&
    [get_property PROGRESS [get_runs synth_1]] ne "100%"} {
    puts "Synthesis status: [get_property STATUS [get_runs synth_1]] / [get_property PROGRESS [get_runs synth_1]]"
}
launch_runs impl_1 -to_step write_bitstream -jobs 6
wait_on_run impl_1
open_run impl_1
report_utilization -file [file join $out b3_utilization.rpt]
report_timing_summary -delay_type max -file [file join $out b3_timing.rpt]
write_hw_platform -fixed -include_bit -force -file [file join $out ttcs2_b3_hw.xsa]
puts "B3 build outputs: [file normalize $out]"
exit
