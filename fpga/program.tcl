# Puts a bitstream on the board over USB. Run by "make program". It's gone when the board loses power.
open_hw_manager
connect_hw_server
open_hw_target
set device [lindex [get_hw_devices xc7a100t*] 0]
set_property PROGRAM.FILE [lindex $argv 0] $device
program_hw_devices $device
puts "PROGRAMMED [lindex $argv 0]"
close_hw_manager
