# Set posit_seg before sourcing: 0=baseline, 1=segmented.
if {![info exists posit_seg]} {set posit_seg 0}
if {$posit_seg ni {0 1}} {
    error "posit_seg must be 0 or 1"
}

set root [file dirname [file dirname [file normalize [info script]]]]
set tag [expr {$posit_seg == 0 ? "baseline" : "segmented"}]
set project_dir [file join $root build synth_$tag]
set report_dir [file join $root reports synth_$tag]

create_project posit_mult_$tag $project_dir -part xc7a35tcpg236-1

# Build a proper Tcl list so paths containing spaces remain intact
set fh [open [file join $root rtl files.f] r]
set source_lines [split [read $fh] "\n"]
close $fh

set rtl_files {}
foreach line $source_lines {
    set line [string trim $line]
    if {$line eq ""} {continue}

    set path [file normalize [file join $root $line]]
    if {![file isfile $path]} {
        error "Missing RTL file: $path"
    }
    lappend rtl_files $path
}
add_files -norecurse $rtl_files

set_property top posit_mult_registered [get_filesets sources_1]
set_property generic \
    "SEGMENTED=$posit_seg NUMERIC_RNE=1" [get_filesets sources_1]

add_files -fileset constrs_1 \
    [list [file join $root vivado posit_mult_ooc.xdc]]

set_property -name {STEPS.SYNTH_DESIGN.ARGS.MORE OPTIONS} \
    -value {-mode out_of_context} \
    -objects [get_runs synth_1]

launch_runs synth_1 -jobs 1
wait_on_run synth_1

set status [get_property STATUS [get_runs synth_1]]
if {![string match "*Complete*" $status]} {
    error "Synthesis did not complete: $status"
}

open_run synth_1
file mkdir $report_dir

report_utilization -hierarchical \
    -file [file join $report_dir utilization_synth.rpt]
report_timing_summary -report_unconstrained \
    -file [file join $report_dir timing_synth.rpt]
report_clocks -file [file join $report_dir clocks.rpt]

write_checkpoint [file join $project_dir "${tag}_synth.dcp"]

set fh [open [file join $report_dir settings.txt] w]
puts $fh "Vivado: [version -short]"
puts $fh "Part: [get_property PART [current_project]]"
puts $fh "Top: [get_property TOP [get_filesets sources_1]]"
puts $fh "Parameters: [get_property GENERIC [get_filesets sources_1]]"
puts $fh "Clock period ns: [get_property PERIOD [get_clocks clk]]"
puts $fh "Synthesis mode: out_of_context"
puts $fh "DSP mapping: automatic"
puts $fh "Run status: $status"
close $fh

puts "SYNTHESIS COMPLETE: $tag"
puts "Reports: $report_dir"