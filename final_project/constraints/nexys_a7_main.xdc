## Nexys A7 constraints for nexys_a7_main_top (terminal + graph + splash)
## Use ONLY this XDC for the main project. Pins per Digilent Nexys-A7-100T-Master.xdc.

## Clock — 100 MHz
set_property -dict { PACKAGE_PIN E3 IOSTANDARD LVCMOS33 } [get_ports CLK100MHZ]
create_clock -add -name sys_clk_pin -period 10.00 -waveform {0 5} [get_ports CLK100MHZ]

## Resets
set_property -dict { PACKAGE_PIN C12 IOSTANDARD LVCMOS33 } [get_ports CPU_RESETN]
set_property -dict { PACKAGE_PIN N17 IOSTANDARD LVCMOS33 } [get_ports BTNC]

## USB-UART (PC -> FPGA)
set_property -dict { PACKAGE_PIN C4 IOSTANDARD LVCMOS33 } [get_ports UART_TXD_IN]

## USB HOST keyboard (onboard PIC24 -> PS/2)
set_property -dict { PACKAGE_PIN F4 IOSTANDARD LVCMOS33 PULLUP true } [get_ports PS2_CLK]
set_property -dict { PACKAGE_PIN B2 IOSTANDARD LVCMOS33 PULLUP true } [get_ports PS2_DATA]

## VGA
set_property -dict { PACKAGE_PIN A3 IOSTANDARD LVCMOS33 } [get_ports {VGA_R[0]}]
set_property -dict { PACKAGE_PIN B4 IOSTANDARD LVCMOS33 } [get_ports {VGA_R[1]}]
set_property -dict { PACKAGE_PIN C5 IOSTANDARD LVCMOS33 } [get_ports {VGA_R[2]}]
set_property -dict { PACKAGE_PIN A4 IOSTANDARD LVCMOS33 } [get_ports {VGA_R[3]}]
set_property -dict { PACKAGE_PIN C6 IOSTANDARD LVCMOS33 } [get_ports {VGA_G[0]}]
set_property -dict { PACKAGE_PIN A5 IOSTANDARD LVCMOS33 } [get_ports {VGA_G[1]}]
set_property -dict { PACKAGE_PIN B6 IOSTANDARD LVCMOS33 } [get_ports {VGA_G[2]}]
set_property -dict { PACKAGE_PIN A6 IOSTANDARD LVCMOS33 } [get_ports {VGA_G[3]}]
set_property -dict { PACKAGE_PIN B7 IOSTANDARD LVCMOS33 } [get_ports {VGA_B[0]}]
set_property -dict { PACKAGE_PIN C7 IOSTANDARD LVCMOS33 } [get_ports {VGA_B[1]}]
set_property -dict { PACKAGE_PIN D7 IOSTANDARD LVCMOS33 } [get_ports {VGA_B[2]}]
set_property -dict { PACKAGE_PIN D8 IOSTANDARD LVCMOS33 } [get_ports {VGA_B[3]}]
set_property -dict { PACKAGE_PIN B11 IOSTANDARD LVCMOS33 } [get_ports VGA_HS]
set_property -dict { PACKAGE_PIN B12 IOSTANDARD LVCMOS33 } [get_ports VGA_VS]

## LEDs
set_property -dict { PACKAGE_PIN H17 IOSTANDARD LVCMOS33 } [get_ports {LED[0]}]
set_property -dict { PACKAGE_PIN K15 IOSTANDARD LVCMOS33 } [get_ports {LED[1]}]
set_property -dict { PACKAGE_PIN J13 IOSTANDARD LVCMOS33 } [get_ports {LED[2]}]
set_property -dict { PACKAGE_PIN N14 IOSTANDARD LVCMOS33 } [get_ports {LED[3]}]
set_property -dict { PACKAGE_PIN R18 IOSTANDARD LVCMOS33 } [get_ports {LED[4]}]
set_property -dict { PACKAGE_PIN V17 IOSTANDARD LVCMOS33 } [get_ports {LED[5]}]
set_property -dict { PACKAGE_PIN U17 IOSTANDARD LVCMOS33 } [get_ports {LED[6]}]
set_property -dict { PACKAGE_PIN U16 IOSTANDARD LVCMOS33 } [get_ports {LED[7]}]
set_property -dict { PACKAGE_PIN V16 IOSTANDARD LVCMOS33 } [get_ports {LED[8]}]
set_property -dict { PACKAGE_PIN T15 IOSTANDARD LVCMOS33 } [get_ports {LED[9]}]
set_property -dict { PACKAGE_PIN U14 IOSTANDARD LVCMOS33 } [get_ports {LED[10]}]
set_property -dict { PACKAGE_PIN T16 IOSTANDARD LVCMOS33 } [get_ports {LED[11]}]
set_property -dict { PACKAGE_PIN V15 IOSTANDARD LVCMOS33 } [get_ports {LED[12]}]
set_property -dict { PACKAGE_PIN V14 IOSTANDARD LVCMOS33 } [get_ports {LED[13]}]
set_property -dict { PACKAGE_PIN V12 IOSTANDARD LVCMOS33 } [get_ports {LED[14]}]
set_property -dict { PACKAGE_PIN V11 IOSTANDARD LVCMOS33 } [get_ports {LED[15]}]

## SW0 — unused (kept for the port list; "lp"/"hp" commands pick the filter)
set_property -dict { PACKAGE_PIN J15 IOSTANDARD LVCMOS33 } [get_ports SW0]

## SW11..SW15 — spectrum dB floor (floor_select: highest switch on wins)
set_property -dict { PACKAGE_PIN T13 IOSTANDARD LVCMOS33 } [get_ports SW11]
set_property -dict { PACKAGE_PIN H6  IOSTANDARD LVCMOS33 } [get_ports SW12]
set_property -dict { PACKAGE_PIN U12 IOSTANDARD LVCMOS33 } [get_ports SW13]
set_property -dict { PACKAGE_PIN U11 IOSTANDARD LVCMOS33 } [get_ports SW14]
set_property -dict { PACKAGE_PIN V10 IOSTANDARD LVCMOS33 } [get_ports SW15]

## The floor is a slow switch setting: don't time it against power_to_db
set_false_path -from [get_ports {SW11 SW12 SW13 SW14 SW15}]
set_false_path -from [get_cells -hier -filter {NAME =~ *u_floor/floor_out_reg*}]

## Onboard PDM microphone (same pins Tim used on FFT-V1 / Nexys A7)
set_property -dict { PACKAGE_PIN J5 IOSTANDARD LVCMOS33 } [get_ports MIC_CLK]
set_property -dict { PACKAGE_PIN H5 IOSTANDARD LVCMOS33 } [get_ports MIC_DATA]
set_property -dict { PACKAGE_PIN F5 IOSTANDARD LVCMOS33 } [get_ports MIC_LRSEL]

## Mono audio jack (boot chime)
set_property -dict { PACKAGE_PIN A11 IOSTANDARD LVCMOS33 } [get_ports AUD_PWM]
set_property -dict { PACKAGE_PIN D12 IOSTANDARD LVCMOS33 } [get_ports AUD_SD]

## Graph logic only updates on the 25 MHz pixel enable -> 4-cycle paths
set_multicycle_path -setup 4 -from [get_cells -hier -filter {NAME =~ *hc_reg* || NAME =~ *vc_reg* || NAME =~ *u_spec/*}] -to [get_cells -hier -filter {NAME =~ *u_spec/*}]
set_multicycle_path -hold 3  -from [get_cells -hier -filter {NAME =~ *hc_reg* || NAME =~ *vc_reg* || NAME =~ *u_spec/*}] -to [get_cells -hier -filter {NAME =~ *u_spec/*}]
