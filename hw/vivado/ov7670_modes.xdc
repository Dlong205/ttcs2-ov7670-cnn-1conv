# OV7670 on J24 + HDMI, Haoyue XC7Z020, PL-only preview.
# J24 pin numbers are header pins; package pins are in comments.

set_property -dict {PACKAGE_PIN N18 IOSTANDARD LVCMOS33} [get_ports clk]
create_clock -name clk -period 20.000 [get_ports clk]

set_property -dict {PACKAGE_PIN G19 IOSTANDARD LVCMOS33} [get_ports rst_n]

# OV7670 DVP / SCCB on J24
set_property -dict {PACKAGE_PIN W10 IOSTANDARD LVCMOS33 PULLUP true} [get_ports cam_scl]   ;# J24-14
set_property -dict {PACKAGE_PIN V10 IOSTANDARD LVCMOS33 PULLUP true} [get_ports cam_sda]   ;# J24-17
set_property -dict {PACKAGE_PIN V11 IOSTANDARD LVCMOS33} [get_ports cam_reset_n]          ;# J24-18
set_property -dict {PACKAGE_PIN U5  IOSTANDARD LVCMOS33} [get_ports cam_pwdn]             ;# J24-29
set_property -dict {PACKAGE_PIN V6  IOSTANDARD LVCMOS33} [get_ports cam_pclk]             ;# J24-10
set_property -dict {PACKAGE_PIN W6  IOSTANDARD LVCMOS33} [get_ports cam_vsync]            ;# J24-9
set_property -dict {PACKAGE_PIN V8  IOSTANDARD LVCMOS33} [get_ports cam_href]             ;# J24-12
set_property -dict {PACKAGE_PIN T5  IOSTANDARD LVCMOS33} [get_ports cam_xclk]             ;# J24-30

set_property -dict {PACKAGE_PIN Y13 IOSTANDARD LVCMOS33} [get_ports {cam_data[0]}]        ;# J24-19
set_property -dict {PACKAGE_PIN Y12 IOSTANDARD LVCMOS33} [get_ports {cam_data[1]}]        ;# J24-20
set_property -dict {PACKAGE_PIN Y6  IOSTANDARD LVCMOS33} [get_ports {cam_data[2]}]        ;# J24-21
set_property -dict {PACKAGE_PIN Y7  IOSTANDARD LVCMOS33} [get_ports {cam_data[3]}]        ;# J24-22
set_property -dict {PACKAGE_PIN Y8  IOSTANDARD LVCMOS33} [get_ports {cam_data[4]}]        ;# J24-23
set_property -dict {PACKAGE_PIN Y9  IOSTANDARD LVCMOS33} [get_ports {cam_data[5]}]        ;# J24-24
set_property -dict {PACKAGE_PIN Y11 IOSTANDARD LVCMOS33} [get_ports {cam_data[6]}]        ;# J24-25
set_property -dict {PACKAGE_PIN W11 IOSTANDARD LVCMOS33} [get_ports {cam_data[7]}]        ;# J24-26

# PCLK is a normal PL IO on this board; allow fabric clock routing.
set_property CLOCK_DEDICATED_ROUTE FALSE [get_nets -of [get_ports cam_pclk]]
create_clock -name cam_pclk -period 40.000 [get_ports cam_pclk]

# XCLK is 25 MHz generated from the 50 MHz board clock.
create_generated_clock -name cam_xclk -source [get_ports clk] -divide_by 2 [get_ports cam_xclk]

# PL LEDs
set_property -dict {PACKAGE_PIN K16 IOSTANDARD LVCMOS33} [get_ports {led[0]}]
set_property -dict {PACKAGE_PIN J16 IOSTANDARD LVCMOS33} [get_ports {led[1]}]
set_property -dict {PACKAGE_PIN K14 IOSTANDARD LVCMOS33} [get_ports {led[2]}]
set_property -dict {PACKAGE_PIN J14 IOSTANDARD LVCMOS33} [get_ports {led[3]}]

# HDMI / DVI TMDS pins
set_property -dict {PACKAGE_PIN Y18 IOSTANDARD TMDS_33} [get_ports {hdmi_tx_p[2]}]
set_property -dict {PACKAGE_PIN Y19 IOSTANDARD TMDS_33} [get_ports {hdmi_tx_n[2]}]
set_property -dict {PACKAGE_PIN Y16 IOSTANDARD TMDS_33} [get_ports {hdmi_tx_p[1]}]
set_property -dict {PACKAGE_PIN Y17 IOSTANDARD TMDS_33} [get_ports {hdmi_tx_n[1]}]
set_property -dict {PACKAGE_PIN W14 IOSTANDARD TMDS_33} [get_ports {hdmi_tx_p[0]}]
set_property -dict {PACKAGE_PIN Y14 IOSTANDARD TMDS_33} [get_ports {hdmi_tx_n[0]}]
set_property -dict {PACKAGE_PIN V20 IOSTANDARD TMDS_33} [get_ports hdmi_clk_p]
set_property -dict {PACKAGE_PIN W20 IOSTANDARD TMDS_33} [get_ports hdmi_clk_n]

# PL user buttons (active-low): VIEW, FILTER, FREEZE
set_property -dict {PACKAGE_PIN G20 IOSTANDARD LVCMOS33 PULLUP true} [get_ports btn_view]
set_property -dict {PACKAGE_PIN H15 IOSTANDARD LVCMOS33 PULLUP true} [get_ports btn_filter]
set_property -dict {PACKAGE_PIN G15 IOSTANDARD LVCMOS33 PULLUP true} [get_ports btn_freeze]
