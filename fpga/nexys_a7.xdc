# Nexys A7-100T pins, from Digilent's Nexys-A7-100T-Master.xdc
set_property -dict { PACKAGE_PIN E3  IOSTANDARD LVCMOS33 } [get_ports clk_100mhz]
set_property -dict { PACKAGE_PIN C12 IOSTANDARD LVCMOS33 } [get_ports cpu_resetn]
set_property -dict { PACKAGE_PIN J15 IOSTANDARD LVCMOS33 } [get_ports load_switch]
set_property -dict { PACKAGE_PIN C4  IOSTANDARD LVCMOS33 } [get_ports uart_rx]
set_property -dict { PACKAGE_PIN D4  IOSTANDARD LVCMOS33 } [get_ports uart_tx]
set_property -dict { PACKAGE_PIN H17 IOSTANDARD LVCMOS33 } [get_ports led]
set_property -dict { PACKAGE_PIN K15 IOSTANDARD LVCMOS33 } [get_ports led_load_mode]
set_property -dict { PACKAGE_PIN J13 IOSTANDARD LVCMOS33 } [get_ports led_load_error]

create_clock -name clk_100mhz -period 10.000 [get_ports clk_100mhz]

# These have no timing relation to the clock
set_false_path -from [get_ports {cpu_resetn load_switch uart_rx}]
set_false_path -to [get_ports {uart_tx led led_load_mode led_load_error}]

set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
