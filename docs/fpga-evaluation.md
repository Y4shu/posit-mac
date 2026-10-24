# FPGA evaluation procedure and limitations

Vivado has not been executed for this delivery. The Tcl flows need first-run
validation with the installed Vivado release. No measured or estimated FPGA
resource, timing or power values are available. No board/bitstream is supplied.

Run `make workloads`, then compare SEG=0 and SEG=1 using the README commands.
Use the same target (registered multiplier or MAC), rounding mode, part, clock,
uncertainty, voltage/temperature, tool strategy, reset/valid patterns, duration,
source revision and operand trace for both. If either fails timing, reduce the
COMMON frequency and rerun both. Unequal throughput is a different experiment.

The flow performs out-of-context synthesis, optimization, placement/routing,
utilization/timing/DRC reports, a timing netlist plus SDF, checked XSim activity
capture, SAIF import into the same routed design, and `report_power`. The core
estimate excludes board I/O-buffer and external board contributions. Inspect
report operating conditions, unconstrained paths, SAIF annotation and confidence.
Missing/poor annotation is not evidence of low power. The script fails before
power comparison if its setup timing check fails.

SAIF hierarchy is tb_power/dut for multiplier or tb_power_mac/dut for MAC. The
fixed capture window follows warm-up and includes the workload and a short tail.
Retain source revision, workload hash, tool version, reports and settings.
XSim command/library handling may need adjustments for your Vivado release.

Natural DSP inference (`auto`) is the primary experiment. `lut` adds max_dsp=0
as a separate mapping-controlled experiment. Never silently compare LUT-only
candidate results to a naturally inferred DSP baseline. Inspect what synthesis
actually produces; it may rewrite operand isolation or merge partial products.

Four deterministic 10000-cycle synthetic workloads are included:

| Workload | Intent |
|---|---|
| uniform | Raw encodings over the broad value/precision range |
| near_one | Mostly full available fraction precision near one |
| low_precision | Powers of two across a broad scale range |
| idle_rich | Mostly zero A with changing B |

All use 90% valid cycles. Invalid inputs still toggle in the supplied interfaces.
Uniform encodings are not uniform real values or a processor application trace.
Application traces need separate collection and matched replay. MAC files reuse
operand/valid streams and add periodic clear and signed subtraction; Python
provides expected full quire/flags/results. Continuous MAC readout activity is
part of this interface and must be represented in both variants.

Fill reports/fpga_results.csv only with values copied from actual reports:
LUT/FF/DSP usage, WNS, period, throughput, estimated dynamic/static/total watts,
annotation confidence/quality, operating conditions and report paths. Leave
unmeasured fields blank, never zero. Compare dynamic and total estimated power,
resources and timing, including negative outcomes.

For a valid matched pair with positive baseline dynamic power:

    savings_percent=100*(baseline_dynamic-candidate_dynamic)/baseline_dynamic

P_dynamic is approximately alpha*C*V^2*f. The design targets switching alpha;
extra mux/control/routing may increase C. Enable fractions are operand statistics,
not switching or energy measurements. RTL traces omit physical glitches; routed
timing activity is still an estimate based on models. Placement variability can
matter when differences are small. Static device power can dominate tiny cores.

`synth_mac.tcl` is an alternate synthesis/route-only entry point. Board evaluation
requires the actual board, pin/clock/reset constraints, transport, measurement rail
and calibrated method. Separate FPGA rail power from total board input power and
control interface contributions. No physical measurements are claimed here.

Primary tool references:
- https://docs.amd.com/r/2023.1-English/ug835-vivado-tcl-commands/synth_design
- https://docs.amd.com/r/2022.2-English/ug835-vivado-tcl-commands/read_saif
- https://docs.amd.com/r/2023.1-English/ug835-vivado-tcl-commands/open_saif
- https://docs.amd.com/r/2023.2-English/ug900-vivado-logic-simulation/Example-SAIF-Tcl-Commands
