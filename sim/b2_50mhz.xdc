# The board clock oscillator is 50 MHz. Integration may use a generated clock
# later; this first pass checks the Conv core against the board clock period.
create_clock -name pl_clk -period 20.000 [get_ports clk]
