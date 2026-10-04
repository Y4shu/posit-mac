# Shared configuration and reports.
proc mac_configure {} {
    global mac_seg mac_mode mac_part mac_period mac_root mac_tag mac_build mac_reports
    if {![info exists mac_seg]} {set mac_seg 0}
    if {![info exists mac_mode]} {set mac_mode 1}
    if {![info exists mac_part]} {set mac_part xc7k70tfbv676-1}
    if {![info exists mac_period]} {set mac_period 10.000}
    if {$mac_seg ni {0 1} || $mac_mode ni {0 1}} {
        error "mac_seg and mac_mode must be 0 or 1"
    }
    if {![string is double -strict $mac_period]} {error "mac_period must be numeric"}
    if {[catch {expr {$mac_period > 0.0 && $mac_period < 1000000.0}} valid_period] || !$valid_period} {
        error "mac_period must be finite and between 0 and 1000000 ns"
    }
    if {[llength [get_parts -quiet $mac_part]] != 1} {
        error "Part unavailable: $mac_part. Install Kintex-7 device support in Vivado."
    }
    set arch [expr {$mac_seg ? "segmented" : "baseline"}]
    set period_tag [string map {. p} [format %.6f $mac_period]]
    set mac_tag "${mac_part}_${arch}_rne${mac_mode}_${period_tag}ns"
    set mac_build [file join $mac_root build mac_characterize $mac_tag]
    set mac_reports [file join $mac_root reports mac_characterize $mac_tag]
    file mkdir $mac_build
    file mkdir $mac_reports
}

proc mac_write_constraints {} {
    global mac_period mac_build
    set xdc [file join $mac_build mac_ooc.xdc]
    set fh [open $xdc w]
    puts $fh {# Standalone interface assumptions; replace for board integration.}
    puts $fh [format {create_clock -name clk -period %.9f [get_ports clk]} $mac_period]
    puts $fh {set_clock_uncertainty 0.200 [get_clocks clk]}
    puts $fh [format {set_input_delay -clock clk -max %.9f [get_ports {a[*] b[*] valid subtract rst clear}]} [expr {$mac_period * 0.1}]]
    puts $fh {set_input_delay -clock clk -min 0.000 [get_ports {a[*] b[*] valid subtract rst clear}]}
    puts $fh [format {set_output_delay -clock clk -max %.9f [get_ports {result[*] out_valid nar overflow}]} [expr {$mac_period * 0.1}]]
    puts $fh {set_output_delay -clock clk -min 0.000 [get_ports {result[*] out_valid nar overflow}]}
    close $fh
    return $xdc
}

proc mac_path_reports {dir label from_cells to_cells} {
    foreach suffix {setup.rpt hold.rpt unavailable.txt} {
        set old_report [file join $dir "${label}_${suffix}"]
        if {[file exists $old_report]} {file delete $old_report}
    }
    set fh [open [file join $dir "${label}_objects.txt"] w]
    puts $fh "Startpoint cells: $from_cells"
    puts $fh "Endpoint cells: $to_cells"
    close $fh
    if {[llength $from_cells] == 0 || [llength $to_cells] == 0} {
        set fh [open [file join $dir "${label}_unavailable.txt"] w]
        puts $fh "Register selection is empty after optimization. Inspect timing_summary.rpt and the synthesized cell names."
        close $fh
        puts "PATH REPORT UNAVAILABLE: $label; see ${label}_objects.txt"
        return
    }
    report_timing -from $from_cells -to $to_cells -delay_type max \
        -max_paths 10 -input_pins -file [file join $dir "${label}_setup.rpt"]
    report_timing -from $from_cells -to $to_cells -delay_type min \
        -max_paths 10 -input_pins -file [file join $dir "${label}_hold.rpt"]
}

proc mac_emit_reports {stage} {
    global mac_seg mac_mode mac_part mac_period mac_reports
    set dir [file join $mac_reports $stage]
    file mkdir $dir
    report_utilization -hierarchical -file [file join $dir utilization.rpt]
    report_timing_summary -delay_type min_max -report_unconstrained \
        -max_paths 10 -file [file join $dir timing_summary.rpt]
    report_clocks -file [file join $dir clocks.rpt]
    check_timing -verbose -file [file join $dir check_timing.rpt]

    set inputs [get_cells -quiet -hierarchical -filter {IS_SEQUENTIAL && (NAME =~ a_q_reg* || NAME =~ b_q_reg* || NAME =~ valid_q_reg* || NAME =~ subtract_q_reg*)}]
    set quire [get_cells -quiet -hierarchical -filter {IS_SEQUENTIAL && NAME =~ *quire_reg*}]
    set results [get_cells -quiet -hierarchical -filter {IS_SEQUENTIAL && NAME =~ result_reg*}]
    mac_path_reports $dir input_to_quire $inputs $quire
    mac_path_reports $dir quire_feedback $quire $quire
    mac_path_reports $dir quire_to_result $quire $results

    set setup_paths [get_timing_paths -quiet -delay_type max -max_paths 1]
    set hold_paths [get_timing_paths -quiet -delay_type min -max_paths 1]
    set wns unavailable
    set whs unavailable
    if {[llength $setup_paths]} {set wns [get_property SLACK $setup_paths]}
    if {[llength $hold_paths]} {set whs [get_property SLACK $hold_paths]}
    set fh [open [file join $dir settings.txt] w]
    puts $fh "Vivado: [version -short]"
    puts $fh "Actual part: [get_property PART [current_project]]"
    puts $fh "Requested part: $mac_part"
    puts $fh "Top: posit_mac_registered"
    puts $fh "SEGMENTED=$mac_seg NUMERIC_RNE=$mac_mode"
    puts $fh "Clock period ns: [get_property PERIOD [get_clocks clk]]"
    puts $fh "Requested period ns: $mac_period"
    puts $fh "Stage: $stage"
    puts $fh "Worst setup slack ns: $wns"
    puts $fh "Worst hold slack ns: $whs"
    puts $fh "DSP mapping: automatic"
    puts $fh "Interface: OOC, I/O max=10% of period, min=0 ns, uncertainty=0.2 ns"
    puts $fh "OOC clock source assumption: BUFGCTRL_X0Y0"
    puts $fh "Latency: request N, quire update N+1, result/out_valid N+2"
    puts $fh "Clear/reset: synchronous, immediate flush of pending operations"
    puts $fh "Completion records flow progress; inspect setup, hold, check_timing and route status."
    close $fh
    puts "MAC [string toupper $stage] COMPLETE: $dir"
    puts "Worst setup slack: $wns ns; worst hold slack: $whs ns"
}
