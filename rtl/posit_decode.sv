`timescale 1ns/1ps
// Finite value = (-1)^sign * significand * 2^(scale-11).
module posit_decode (
  input logic [15:0] bits,
  output logic sign, is_zero, is_nar,
  output logic signed [6:0] scale,
  output logic [11:0] significand,
  output logic signed [4:0] regime_k,
  output logic [1:0] exponent,
  output logic [3:0] fraction_width
);
  logic [15:0] magnitude;
  logic regime_bit, running;
  integer i, run, cursor, k, e, f, fraction, m;
  always_comb begin
    sign=bits[15];
    is_zero=(bits==16'h0000);
    is_nar=(bits==16'h8000);
    magnitude=sign ? (~bits+16'd1) : bits;
    regime_bit=magnitude[14];
    run=0; running=1;
    for (i=14;i>=0;i=i-1) begin
      if (running && magnitude[i]==regime_bit) run=run+1;
      else running=0;
    end
    k=regime_bit ? run-1 : -run;
    cursor=14-run;
    if (cursor>=0) cursor=cursor-1;
    e=0;
    for (i=0;i<2;i=i+1) begin
      e=e<<1;
      if (cursor>=0) begin
        e=e|((int'(magnitude)>>cursor)&1);
        cursor=cursor-1;
      end
    end
    f=cursor+1;
    fraction=int'(magnitude)&((1<<f)-1);
    m=0;
    if (!is_zero && !is_nar) m=((1<<f)|fraction)<<(11-f);
    regime_k=5'(k); exponent=2'(e); fraction_width=4'(f);
    scale=7'(4*k+e); significand=12'(m);
    if (is_zero || is_nar) begin
      regime_k=0;exponent=0;fraction_width=0;scale=0;
    end
  end
endmodule
