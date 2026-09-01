# Mathematical and state specification

Reference: Posit Working Group, *Standard for Posit Arithmetic (2022)*,
https://posithub.org/docs/posit_standard-2.pdf, sections 3-5. This implements an
arithmetic subset, not the full standard's required mathematical library.
The earlier uploaded 2019 hardware-cost paper uses es=1 for posit16; its widths
and quire sizes must not be copied into this es=2 project.

## Posit decoding

n=16, es=2, useed=16. 0x0000 is zero; 0x8000 is NaR. There is no signed zero,
IEEE infinity, subnormal class or NaN payload. A NaR multiplication operand
produces NaR, including zero times NaR.

For a finite nonzero encoding u, record s=u[15]. Decode the magnitude encoding
(-u) mod 2^16 if s=1; otherwise decode u. Clearing the sign bit is incorrect.

Starting at bit14 count r identical regime bits. k=r-1 for ones, k=-r for zeros.
Consume an opposite termination bit if present. An all-one maxpos regime has no
explicit termination. Read up to two exponent bits most significant first;
missing low bits are zero, so one available `1` means exponent 2. Let the remaining
f fraction bits be integer F. Then

    x = (-1)^s * (2^f+F) * 2^(4k+e-f)

The implicit one is always present for finite nonzero values. The independent
Python `direct_value` uses the standard's original signed fields instead:

    x = (1-3s+fraction) * 2^((1-2s)*(4k+e+s))

Both algorithms are checked for every 16-bit encoding.

The shortest regime consumes 2 bits, leaving at most 16-1-2-2=11 fraction bits.
The decoded representation is unsigned Q1.11:

    M=(2^f+F) << (11-f), scale=4k+e
    x=(-1)^s * M * 2^(scale-11)

For finite nonzero values: 2048<=M<=4095, -56<=scale<=56. Special operands have
zero numeric fields; their raw sign bit is not a mathematical sign for NaR.

Examples: 0x4000=1, 0x4800=2, 0x3800=1/2, 0xC000=-1, 0x0001=2^-56,
0x7FFF=2^56, 0x7FFE=2^52, 0x0002=2^-52.

## Exact product, scale and normalization

P=Ma*Mb occupies 24 bits. Its exact magnitude is P*2^(scale_a+scale_b-22).
P/2^22 lies in [1,4). P[23]=1 means the normalized scale gains one; no precision
bits may be lost by a simple normalization shift. This implementation preserves
P by aligning it exactly onto the quire grid before shared encoding.

Quire-unit magnitude U=P*2^(scale_a+scale_b+90). Shift range is -22..202.
Every posit is an integer multiple of 2^-56, so every product is an integer
multiple of 2^-112. Any right-shifted product bits are therefore guaranteed zero.
The RTL vectors compare the entire aligned integer, including the minimum product.
The encoder finds the highest one and serializes regime/exponent/fraction from
that normalized position, preserving guard and sticky information.

## Rounding modes

Default numerical RNE (NUMERIC_RNE=1, Python mode `rne`) chooses the closest
numerical posit value. At an arithmetic midpoint choose the even encoding LSB.
Zero is a candidate: minpos/2 ties to zero; smaller magnitudes round to zero.
Magnitudes beyond maxpos saturate. Sign is applied after rounding positive
magnitude. NaR is handled independently.

Posit 2022 (NUMERIC_RNE=0, `posit2022`) follows section 4.1: nonzero underflow
clamps to signed minpos; overflow clamps to signed maxpos. For neighboring positive
codes lo and hi, its threshold is the 17-bit posit `(lo<<1)|1`, still with es=2.
Ties select the even endpoint. This corresponds to guard/sticky/even rounding of
the serialized posit stream with explicit clamps.

When exponent/regime fields are truncated, the standard threshold need not be
an arithmetic midpoint. Between 2^52 and 2^56, the numerical midpoint is 8.5*2^52,
but the appended-bit threshold is 4*2^52. At 5*2^52, numerical mode returns 0x7FFE
and posit2022 mode returns 0x7FFF. Both modes are explicitly implemented/tested.

Numeric RTL mode decodes the lower candidate and its successor on the same exact
grid, comparing 2U with lower+upper in 257 bits. Python uses a table of exact
values and binary search. The serialized G&(S|L) formula alone is not a general
proof of numerical nearest rounding at all posit field boundaries.

## Quire width, binary point and overflow

minpos=2^-56 and maxpos=2^56. Their products range down to 2^-112 and up to 2^112.
The 2022 quire16 has 16*n=256 bits, LSB weight 2^(16-8n)=2^-112:

    numerical quire value = signed_integer_Q * 2^-112

Field widths: sign1 + carry31 + integral112 + fractional112 =256.
The most-negative two's-complement raw pattern is reserved for NaR. Hence the
finite raw range is symmetric, -(2^255-1)..+(2^255-1), numerical magnitude below
2^143. Maximum product occupies raw bit224. Up to 2^31-1 same-sign maximum products
fit; the 2^31-th overflows. Exact accumulation never means unlimited accumulation.

A 257-bit signed intermediate detects both signs of overflow and entry into the
reserved code. Project policy is to write NaR and set sticky NaR/overflow until
clear/reset, never silently wrap. A NaR operand sets NaR without independently
setting overflow. Reset > clear > accepted operation > hold. Clear discards a
simultaneous product. Subtraction XORs product sign before exact addition.
