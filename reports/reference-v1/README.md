# Measured reference MAC results

These are the original Vivado 2024.1 full-MAC synthesis and route reports from the
uploaded reference experiment. Target: xc7k70tfbv676-1. Clock: 10 ns. Rounding:
NUMERIC_RNE=1. Baseline/segmented configurations are kept in separate folders.

Both designs are fully routed, with zero routing errors, and both fail setup and
hold timing at 100 MHz. These are reference v1 results, not measurements of the
pending pipelined v2 implementation.

Each folder retains its settings, utilization, timing summary, individual path
reports, constraint checks, and routed-stage DRC/route status. Report headers
retain their original tool dates, host and source paths as measurement provenance.
