# Reopen the saved checkpoint and regenerate synthesis reports.
set pipe_root [file dirname [file dirname [file normalize [info script]]]]
source [file join $pipe_root vivado mac_pipeline_common.tcl]
pipe_configure
set checkpoint [file join $pipe_build synth.dcp]
if {![file isfile $checkpoint]} {
    error "Missing checkpoint: $checkpoint. Check pipe_seg, pipe_mode, pipe_part and pipe_period."
}
if {[llength [get_projects -quiet]]} {close_project}
open_checkpoint $checkpoint
if {[get_property PART [current_project]] ne $pipe_part} {error "Checkpoint part mismatch"}
if {[llength [get_clocks -quiet clk]] != 1} {error "Checkpoint clock clk is missing"}
if {abs([get_property PERIOD [get_clocks clk]] - $pipe_period) > 0.000001} {
    error "Checkpoint clock period mismatch"
}
pipe_emit_reports synth
