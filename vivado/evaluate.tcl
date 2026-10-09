# Run from repository root after generating workloads.
# vivado -mode batch -source vivado/evaluate.tcl -tclargs SEG MODE WORKLOAD PART PERIOD MAPPING ?TARGET?
# SEG=0 baseline, 1 segmented. MODE=1 numeric RNE, 0 posit2022.
# MAPPING=auto|lut; TARGET=mult(default)|mac. No board-specific pinout.
if {$argc ni {7 8}} {error "Expected SEG MODE WORKLOAD PART PERIOD MAPPING ?TARGET?"}
lassign $argv seg mode workload part period mapping target
if {$target eq ""} {set target mult}
if {$target ni {mult mac}} {error "Target must be mult or mac"}
if {$seg ni {0 1} || $mode ni {0 1}} {error "SEG/MODE must be 0 or 1"}
if {$workload ni {uniform near_one low_precision idle_rich}} {error "Unknown workload"}
if {$mapping ni {auto lut}} {error "Mapping must be auto or lut"}
if {![string is double -strict $period] || $period<=0} {error "Invalid period"}
set top [expr {$target eq "mac" ? "posit_mac" : "posit_mult_registered"}]
set tb [expr {$target eq "mac" ? "tb_power_mac" : "tb_power"}]
set prefix [expr {$target eq "mac" ? "power_mac_" : "power_"}]
set root [pwd]
set tag "${target}_seg${seg}_rne${mode}_${workload}_${mapping}"
set out [file normalize "build/vivado/$tag"]
file mkdir $out
set vector [file normalize "vectors/${prefix}${workload}.txt"]
if {![file exists $vector]} {error "Generate workloads first"}
set fp [open rtl/files.f r]
set sources [split [string trim [read $fp]] "\n"]
close $fp
create_project -in_memory -part $part
foreach src $sources {read_verilog -sv $src}
set opts [list -top $top -part $part -mode out_of_context -flatten_hierarchy rebuilt \
  -generic SEGMENTED=$seg -generic NUMERIC_RNE=$mode]
if {$mapping eq "lut"} {lappend opts -max_dsp 0}
synth_design {*}$opts
create_clock -name clk -period $period [get_ports clk]
set_clock_uncertainty 0.2 [get_clocks clk]
if {$target eq "mult"} {
  set inports {a[*] b[*] valid rst}
  set outports {result[*] out_valid}
} else {
  set inports {a[*] b[*] valid rst clear subtract}
  set outports {result[*] quire[*] nar overflow segment_en[*]}
}
set_input_delay [expr {$period*0.1}] -clock clk [get_ports $inports]
set_output_delay [expr {$period*0.1}] -clock clk [get_ports $outports]
report_utilization -hierarchical -file "$out/utilization_synth.rpt"
report_timing_summary -file "$out/timing_synth.rpt"
write_checkpoint -force "$out/synth.dcp"
opt_design
place_design
phys_opt_design
route_design
report_utilization -hierarchical -file "$out/utilization_route.rpt"
report_timing_summary -report_unconstrained -file "$out/timing_route.rpt"
report_drc -file "$out/drc.rpt"
write_checkpoint -force "$out/route.dcp"
write_verilog -force -mode timesim -sdf_anno false "$out/route.v"
write_sdf -force "$out/route.sdf"
set fp [open "$out/settings.txt" w]
puts $fp "Vivado=[version -short]\npart=$part\nperiod_ns=$period\nsegmented=$seg\nnumeric_rne=$mode\nworkload=$workload\nmapping=$mapping\ntarget=$target"
if {[catch {exec git rev-parse HEAD} revision]} {set revision unavailable}
if {[catch {exec git status --porcelain} dirty]} {set dirty unknown}
puts $fp "revision=$revision\nworking_tree_changes=$dirty"
close $fp
file copy -force $vector "$out/workload.txt"
set worst [get_timing_paths -max_paths 1 -setup]
if {[llength $worst]==0} {error "No setup timing path found"}
if {[get_property SLACK $worst]<0} {error "Timing failed; choose a feasible common clock for BOTH variants"}
set saif [file join $out activity.saif]
set glbl [file join $::env(XILINX_VIVADO) data verilog src glbl.v]
set oldpwd [pwd]
cd $out
exec xvlog route.v $glbl > xvlog_netlist.log 2>@1
exec xvlog --sv -d POST_IMPL [file join $root tb ${tb}.sv] > xvlog_tb.log 2>@1
exec xelab xil_defaultlib.$tb xil_defaultlib.glbl -s power_snapshot \
  -L simprims_ver -L unisims_ver -L unimacro_ver -L secureip -debug typical \
  -generic_top CLOCK_PERIOD=$period -generic_top NUMERIC_RNE=$mode \
  -sdfmax /${tb}/dut=route.sdf > xelab.log 2>@1
set fp [open capture.tcl w]
set warmup [expr {200.0+20.0*$period}]
puts $fp "run ${warmup}ns"
puts $fp "open_saif {$saif}"
puts $fp "log_saif \[get_objects -r /${tb}/dut/*\]"
puts $fp "run [expr {10002.0*$period}]ns"
puts $fp {close_saif}
puts $fp "if {\[get_value /${tb}/finished\] != 1} {error {Workload did not complete}}"
puts $fp {quit}
close $fp
exec xsim power_snapshot -tclbatch capture.tcl -testplusarg VECTORS=$vector > xsim.log 2>@1
cd $oldpwd
if {![file exists $saif]} {error "SAIF missing"}
read_saif -strip_path ${tb}/dut -out_file "$out/saif_annotation.rpt" $saif
report_power -file "$out/power_route.rpt"
puts "Saved $out. Inspect annotation, timing and operating conditions before comparing power."
