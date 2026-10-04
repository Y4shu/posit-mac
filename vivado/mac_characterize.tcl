# Full MAC with registered input/output boundaries.
# Set mac_seg=0 or 1 and mac_period=10.000 before sourcing.
set mac_root [file dirname [file dirname [file normalize [info script]]]]
source [file join $mac_root vivado mac_characterize_common.tcl]
mac_configure

if {[llength [get_projects -quiet]]} {close_project}
create_project -in_memory -part $mac_part
set fh [open [file join $mac_root rtl files.f] r]
set source_lines [split [read $fh] "\n"]
close $fh
foreach line $source_lines {
    set line [string trim $line]
    if {$line eq "" || [string match {#*} $line]} {continue}
    set path [file normalize [file join $mac_root $line]]
    if {![file isfile $path]} {error "Missing RTL: $path"}
    read_verilog -sv [list $path]
}
# Load timing constraints before synthesis.
read_xdc [list [mac_write_constraints]]
synth_design -top posit_mac_registered -part $mac_part -mode out_of_context \
    -flatten_hierarchy rebuilt -generic SEGMENTED=$mac_seg -generic NUMERIC_RNE=$mac_mode

if {[llength [get_clocks -quiet clk]] != 1} {error "Clock constraint was not loaded"}
if {abs([get_property PERIOD [get_clocks clk]] - $mac_period) > 0.000001} {
    error "Clock period does not match mac_period"
}
if {[llength [get_sites -quiet BUFGCTRL_X0Y0]] != 1} {
    error "Expected OOC clock source BUFGCTRL_X0Y0 is unavailable on $mac_part"
}
set_property HD.CLK_SRC BUFGCTRL_X0Y0 [get_ports clk]
write_checkpoint -force [file join $mac_build synth.dcp]
mac_emit_reports synth
puts "Checkpoint: [file join $mac_build synth.dcp]"
