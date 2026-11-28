# Shared configuration and reports.
proc pipe_configure {} {
    global pipe_seg pipe_mode pipe_part pipe_period pipe_root pipe_tag pipe_build pipe_reports
    if {![info exists pipe_seg]} {set pipe_seg 0}
    if {![info exists pipe_mode]} {set pipe_mode 1}
    if {![info exists pipe_part]} {set pipe_part xc7k70tfbv676-1}
    if {![info exists pipe_period]} {set pipe_period 10.000}
    if {$pipe_seg ni {0 1} || $pipe_mode ni {0 1}} {
        error "pipe_seg and pipe_mode must be 0 or 1"
    }
    if {![string is double -strict $pipe_period]} {error "pipe_period must be numeric"}
    if {[catch {expr {$pipe_period > 0.0 && $pipe_period < 1000000.0}} valid_period] || !$valid_period} {
        error "pipe_period must be finite and between 0 and 1000000 ns"
    }
    if {[llength [get_parts -quiet $pipe_part]] != 1} {
        error "Part unavailable: $pipe_part. Install Kintex-7 device support in Vivado."
    }
    set arch [expr {$pipe_seg ? "segmented" : "baseline"}]
    set period_tag [string map {. p} [format %.6f $pipe_period]]
    set pipe_tag "${pipe_part}_${arch}_rne${pipe_mode}_${period_tag}ns"
    set pipe_build [file join $pipe_root build mac_pipeline_v2 $pipe_tag]
    set pipe_reports [file join $pipe_root reports mac_pipeline_v2 $pipe_tag]
    file mkdir $pipe_build
    file mkdir $pipe_reports
}

proc pipe_write_constraints {} {
    global pipe_period pipe_build
    set xdc [file join $pipe_build pipe_ooc.xdc]
    set fh [open $xdc w]
    puts $fh {# Standalone interface assumptions; replace for board integration.}
    puts $fh [format {create_clock -name clk -period %.9f [get_ports clk]} $pipe_period]
    puts $fh {set_clock_uncertainty 0.200 [get_clocks clk]}
    puts $fh [format {set_input_delay -clock clk -max %.9f [get_ports {a[*] b[*] valid subtract rst clear}]} [expr {$pipe_period * 0.1}]]
    puts $fh {set_input_delay -clock clk -min 0.000 [get_ports {a[*] b[*] valid subtract rst clear}]}
    puts $fh [format {set_output_delay -clock clk -max %.9f [get_ports {result[*] out_valid nar overflow}]} [expr {$pipe_period * 0.1}]]
    puts $fh {set_output_delay -clock clk -min 0.000 [get_ports {result[*] out_valid nar overflow}]}
    close $fh
    return $xdc
}

proc pipe_path_reports {dir label from_cells to_cells} {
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

proc pipe_emit_reports {stage} {
    global pipe_seg pipe_mode pipe_part pipe_period pipe_reports
    set dir [file join $pipe_reports $stage]
    file mkdir $dir
    report_utilization -hierarchical -file [file join $dir utilization.rpt]
    report_timing_summary -delay_type min_max -report_unconstrained \
        -max_paths 10 -file [file join $dir timing_summary.rpt]
    report_clocks -file [file join $dir clocks.rpt]
    check_timing -verbose -file [file join $dir check_timing.rpt]

    set input_regs [get_cells -quiet -hierarchical -filter {IS_SEQUENTIAL && (NAME =~ a_q_reg* || NAME =~ b_q_reg*)}]
    set decoded [get_cells -quiet -hierarchical -filter {IS_SEQUENTIAL && (NAME =~ a_1_reg* || NAME =~ b_1_reg* || NAME =~ scale_1_reg* || NAME =~ sign_1_reg*)}]
    set product [get_cells -quiet -hierarchical -filter {IS_SEQUENTIAL && NAME =~ product_2_reg*}]
    set dsps [get_cells -quiet -hierarchical -filter {REF_NAME =~ DSP48*}]
    set aligned [get_cells -quiet -hierarchical -filter {IS_SEQUENTIAL && NAME =~ aligned_3_reg*}]
    set term [get_cells -quiet -hierarchical -filter {IS_SEQUENTIAL && NAME =~ term_4_reg*}]
    set quire [get_cells -quiet -hierarchical -filter {IS_SEQUENTIAL && NAME =~ *acc/quire_reg*}]
    set magnitude [get_cells -quiet -hierarchical -filter {IS_SEQUENTIAL && NAME =~ magnitude_6_reg*}]
    set encoder [get_cells -quiet -hierarchical -filter {IS_SEQUENTIAL && NAME =~ *enc/*}]
    # DSP register absorption can replace fabric operand/product register cells.
    pipe_path_reports $dir decode $input_regs [concat $decoded $dsps]
    pipe_path_reports $dir multiply [concat $decoded $dsps] [concat $product $dsps]
    pipe_path_reports $dir align [concat $product $dsps] $aligned
    pipe_path_reports $dir signed_term $aligned $term
    pipe_path_reports $dir term_to_quire $term $quire
    pipe_path_reports $dir quire_feedback $quire $quire
    pipe_path_reports $dir quire_magnitude $quire $magnitude
    pipe_path_reports $dir encoder_pipeline [concat $magnitude $encoder] $encoder
    set regs [all_registers -cells]
    pipe_path_reports $dir all_internal $regs $regs

    set setup_paths [get_timing_paths -quiet -delay_type max -max_paths 1]
    set hold_paths [get_timing_paths -quiet -delay_type min -max_paths 1]
    set wns unavailable
    set whs unavailable
    if {[llength $setup_paths]} {set wns [get_property SLACK $setup_paths]}
    if {[llength $hold_paths]} {set whs [get_property SLACK $hold_paths]}
    set internal_wns unavailable
    set internal_whs unavailable
    if {[llength $regs]} {
        set internal_setup [get_timing_paths -quiet -from $regs -to $regs -delay_type max -max_paths 1]
        set internal_hold [get_timing_paths -quiet -from $regs -to $regs -delay_type min -max_paths 1]
        if {[llength $internal_setup]} {set internal_wns [get_property SLACK $internal_setup]}
        if {[llength $internal_hold]} {set internal_whs [get_property SLACK $internal_hold]}
    }
    set fh [open [file join $dir settings.txt] w]
    puts $fh "Vivado: [version -short]"
    puts $fh "Actual part: [get_property PART [current_project]]"
    puts $fh "Requested part: $pipe_part"
    puts $fh "Top: posit_mac_pipelined"
    puts $fh "SEGMENTED=$pipe_seg NUMERIC_RNE=$pipe_mode"
    puts $fh "Clock period ns: [get_property PERIOD [get_clocks clk]]"
    puts $fh "Requested period ns: $pipe_period"
    puts $fh "Stage: $stage"
    puts $fh "Worst setup slack ns: $wns"
    puts $fh "Worst hold slack ns: $whs"
    puts $fh "Internal register-to-register setup slack ns: $internal_wns"
    puts $fh "Internal register-to-register hold slack ns: $internal_whs"
    puts $fh "DSP mapping: automatic"
    puts $fh "Interface: OOC, I/O max=10% of period, min=0 ns, uncertainty=0.2 ns"
    puts $fh "OOC clock source assumption: BUFGCTRL_X0Y0"
    puts $fh "Latency: request N, quire update N+5, result/out_valid N+14"
    puts $fh "Clear/reset: synchronous, immediate flush of pending operations"
    puts $fh "Completion records flow progress; inspect setup, hold, check_timing and route status."
    close $fh
    puts "MAC PIPELINE V2 [string toupper $stage] COMPLETE: $dir"
    puts "Worst setup slack: $wns ns; worst hold slack: $whs ns"
}
