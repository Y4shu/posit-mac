# vivado -mode batch -source vivado/synth_mac.tcl -tclargs SEG MODE PART PERIOD
if {$argc!=4} {error "Expected SEG MODE PART PERIOD"}
lassign $argv seg mode part period
if {$seg ni {0 1} || $mode ni {0 1}} {error "Invalid boolean"}
if {![string is double -strict $period] || $period<=0} {error "Invalid period"}
set out "build/vivado/mac_seg${seg}_rne${mode}"
file mkdir $out
create_project -in_memory -part $part
set fp [open rtl/files.f r]
set sources [split [string trim [read $fp]] "\n"]
close $fp
foreach src $sources {read_verilog -sv $src}
synth_design -top posit_mac -part $part -mode out_of_context \
  -generic SEGMENTED=$seg -generic NUMERIC_RNE=$mode
create_clock -name clk -period $period [get_ports clk]
set_clock_uncertainty 0.2 [get_clocks clk]
set_input_delay [expr {$period*0.1}] -clock clk [get_ports {a[*] b[*] valid rst clear subtract}]
set_output_delay [expr {$period*0.1}] -clock clk [get_ports {result[*] quire[*] nar overflow segment_en[*]}]
report_utilization -hierarchical -file "$out/utilization_synth.rpt"
opt_design
place_design
phys_opt_design
route_design
report_timing_summary -report_unconstrained -file "$out/timing_route.rpt"
report_utilization -hierarchical -file "$out/utilization_route.rpt"
report_drc -file "$out/drc.rpt"
write_checkpoint -force "$out/route.dcp"
