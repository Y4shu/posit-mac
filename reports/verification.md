# Fresh verification of the recreated delivery

The previous local download was removed by workspace maintenance. This source
was recreated from code retained in the conversation and tested again. The old
archive and its Git commit were not recovered. The results below are from the
fresh local executions accompanying these files, not inferred from earlier claims.

| Check | Observed result |
|---|---|
| Python regression | 12 test groups passed |
| Python decode comparison | All 65536 encodings agree with direct signed formula |
| Python encode/decode round trips | All 65536 encodings in both modes passed |
| Python rounding | All adjacent positive boundaries and negative symmetry passed |
| Python product grid | 20000 seeded product/alignment/segmentation cases passed |
| Python MAC | 300 random 32-term dots agree with independent exact Fraction sums |
| RTL decoder | All 65536 encodings passed |
| RTL segmented significand multiplier | All 16777216 raw 12-bit pairs plus disabled case passed |
| RTL encoder | 206653 vectors passed in both modes |
| RTL posit multiplication | 87136 pairs passed, both architectures/modes, exact alignment |
| RTL MAC | 5008 cycles passed across four configurations, full quire and outputs |
| Quire unit | Both overflow signs, NaR reservation, sticky flags and clear priority passed |
| Registered multiplier | 87136 transactions passed, both architectures, valid latency/drain |
| Workload drivers | 16 multiplier +16 MAC runs of 10000 cycles passed |
| Independent pyslang front end | Zero errors; 35 signedness/unused-connection diagnostics retained |

Evidence: python_tests.txt, rtl_results.json, mult_power_tb_results.json,
mac_power_tb_results.json, slang_results.json, slang_diagnostics.txt and evidence.json.
Counts are coverage for their stated domains; arithmetic operand pairs and
sequential histories are not exhaustive. Python uses no external posit binary
library: independent formulas/algorithms and exact arithmetic provide cross-checks.

Tools: Python 3.12; local Verilator distribution 5.48.0 (footer says 5.49), GCC
C++20; pyslang 12.0.0. Verilator width/latch/loop warnings were fatal. Only unused
signals/constants and empty output connections were suppressed. Verilator's
mostly two-state behavior does not establish four-state X propagation.

The initial restored RTL compile exposed missing whitespace in a ternary after
a hexadecimal literal. That lexical error was corrected before the fresh passing
runs. The numerical algorithms and interfaces retain the described project scope.

No Vivado execution, routed timing validation, utilization or power estimation
has been performed. The Tcl scripts need first-run validation with the user's
Vivado version. No board measurements, bitstream or processor-specific RISC
adapter exists. The MAC is unpipelined with combinational rounded readout.

Default numerical RNE and optional posit2022 rounding are explicitly distinct.
Both variants must use the same contract for a comparison. This arithmetic subset
is not a claim of full-system Posit Standard compliance. Enable ratios are operand
statistics, not measured switching or power. No power saving is claimed.
