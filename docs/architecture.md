# Architecture and module guide

The supported format is fixed to posit<16,2>. Parameters select segmentation
and rounding mode, rather than pretending arbitrary widths have been verified.

| Module | Responsibility |
|---|---|
| posit_pkg | Format constants and NaR encodings |
| posit_decode | Class, two's-complement magnitude, regime, exponent, Q1.11 |
| segment_enable | Nonzero segment tests for LL/LH/HL/HH |
| significand_mult | Conventional 12x12 or exact segmented 6x6 partial products |
| posit_product | Two decoders, sign XOR, widened scale sum, exact significand product |
| product_align | Exact product conversion to quire units |
| round_rne | Guard/sticky/even increment of serialized stream |
| posit_encode | Leading-one normalization, packing and selected rounding contract |
| posit_multiplier | Standalone product, alignment and encoder integration |
| quire_accumulator | Quire state, exact signed sum, priority and overflow handling |
| posit_mac | Unrounded product into quire, shared readout encoder |
| posit_mult_registered | Equal input/output register boundaries for comparison |

## Exact segmentation and isolation

Split each 12-bit significand as A=AL+64AH and B=BL+64BH, with 6-bit segments.
Then AB=AL*BL +64(AL*BH+AH*BL)+4096(AH*BH). Each partial product needs 12 bits.
Extend each to 24 bits before shifts and additions so expression widths cannot
truncate the result. 6+6 is a simple candidate, not a measured optimal split.

A term is necessary iff both participating segments are nonzero. Enables use
actual segment values and finite/nonzero class flags. A fraction-width-only rule
is insufficient. Left-aligned short fractions create trailing zeros; full-width
fractions can also happen to have a zero low segment. The high segment contains
the hidden one for every finite nonzero magnitude, so HH is always needed there.

Disabled terms get zero on BOTH inputs before multiplication. Output gating alone
cannot establish reduced internal switching. No combinational clock gating is
used. Enable transitions may glitch; synthesis may rewrite or merge the intended
structure. FPGA power remains an implementation/evaluation question.

Both variants share decoder, encoder, rounding and interfaces. The baseline uses
a direct 12x12 expression; the segmented version adds detection, muxes and
partial-product adders. Conventional multiplication may map to an efficient DSP;
manual segmentation may increase LUTs/routing and worsen power or timing.

## Normalization, encoding and MAC

All exact products and quire values use integer units of 2^-112 at the encoder.
A 256-bit leading detector finds scale, and a 320-bit stream covers all available
precision plus regime/exponent overhead. Numerical RNE additionally decodes the
two neighboring candidates and compares the exact midpoint. This is a clear
correctness-oriented implementation; the wide encoder/shifters may dominate FPGA
cost. A later compact product interface can be explored equally for both variants.

The MAC bypasses rounded standalone products. It aligns the exact 24-bit product
and performs signed addition on the quire. Readout is a combinational view;
reading it does not round the stored state. It may toggle every accumulation
cycle. Output-request gating or an extra register would be a future interface
change that must be applied fairly to comparison variants.

Synchronous reset > clear > valid > hold. Invalid MAC cycles hold quire state,
but the product path may still switch. The registered multiplier shell samples
all operands even if valid=0, shifting validity alongside the result; no valid-based
activity suppression is implied. Inputs sampled at edge t produce output at t+1.

The MAC has no internal pipeline. One operation per cycle requires the full input
path to meet that clock period. Quire-to-posit readout also needs an output timing
constraint. Processor issue/stall/flush/commit and quire context switching are
outside this arithmetic block and must be designed for the chosen RISC interface.
