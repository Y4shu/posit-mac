# Pipelined full MAC; original characterization files remain separate.
# Set pipe_seg=0 or 1 and pipe_period=10.000 before sourcing.
set pipe_root [file dirname [file dirname [file normalize [info script]]]]
source [file join $pipe_root vivado mac_pipeline_common.tcl]
pipe_configure

if {[llength [get_projects -quiet]]} {close_project}
create_project -in_memory -part $pipe_part
set fh [open [file join $pipe_root rtl pipeline_files.f] r]
set source_lines [split [read $fh] "\n"]
close $fh
foreach line $source_lines {
    set line [string trim $line]
    if {$line eq "" || [string match {#*} $line]} {continue}
    set path [file normalize [file join $pipe_root $line]]
    if {![file isfile $path]} {error "Missing RTL: $path"}
    read_verilog -sv [list $path]
}
# Load timing constraints before synthesis.
read_xdc [list [pipe_write_constraints]]
synth_design -top posit_mac_pipelined -part $pipe_part -mode out_of_context \
    -flatten_hierarchy rebuilt -generic SEGMENTED=$pipe_seg -generic NUMERIC_RNE=$pipe_mode

if {[llength [get_clocks -quiet clk]] != 1} {error "Clock constraint was not loaded"}
if {abs([get_property PERIOD [get_clocks clk]] - $pipe_period) > 0.000001} {
    error "Clock period does not match pipe_period"
}
if {[llength [get_sites -quiet BUFGCTRL_X0Y0]] != 1} {
    error "Expected OOC clock source BUFGCTRL_X0Y0 is unavailable on $pipe_part"
}
set_property HD.CLK_SRC BUFGCTRL_X0Y0 [get_ports clk]
write_checkpoint -force [file join $pipe_build synth.dcp]
pipe_emit_reports synth
puts "Checkpoint: [file join $pipe_build synth.dcp]"
