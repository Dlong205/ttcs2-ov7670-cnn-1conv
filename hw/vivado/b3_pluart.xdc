# Haoyue board: on-board CH340 is wired to PL header W8/W9.
# PS UART0 is routed through EMIO to these PL pins.
# CH340 TX -> W8 (FPGA RX), CH340 RX <- W9 (FPGA TX).
set_property PACKAGE_PIN W8 [get_ports uart_rxd]
set_property PACKAGE_PIN W9 [get_ports uart_txd]
set_property IOSTANDARD LVCMOS33 [get_ports uart_rxd]
set_property IOSTANDARD LVCMOS33 [get_ports uart_txd]
