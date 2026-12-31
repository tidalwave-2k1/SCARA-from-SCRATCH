## Basys 3 constraints for Report 3 (Dec 27 - Jan 2): MicroBlaze + UART Lite only.
## The port names must match the external ports of the block design:
##   clk_100mhz, reset, uart_rxd, uart_txd
## Put this file in its OWN constraint set so it does not clash with basys3_Dec13-19.xdc.

## 100 MHz clock
set_property -dict { PACKAGE_PIN W5 IOSTANDARD LVCMOS33 } [get_ports clk_100mhz]
create_clock -add -name sys_clk_pin -period 10.00 -waveform {0 5} [get_ports clk_100mhz]

## Reset = center button (BTNC, active high)
set_property -dict { PACKAGE_PIN U18 IOSTANDARD LVCMOS33 } [get_ports reset]

## USB-UART bridge on the micro-USB port
## uart_rxd = the FPGA receives (the bridge transmits), uart_txd = the FPGA transmits
set_property -dict { PACKAGE_PIN B18 IOSTANDARD LVCMOS33 } [get_ports uart_rxd]
set_property -dict { PACKAGE_PIN A18 IOSTANDARD LVCMOS33 } [get_ports uart_txd]

## Board configuration
set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
set_property BITSTREAM.GENERAL.COMPRESS TRUE [current_design]
set_property BITSTREAM.CONFIG.SPI_BUSWIDTH 4 [current_design]
set_property CONFIG_MODE SPIx4 [current_design]
