`timescale 1ns/1ps
// Exact unrounded product shared by the standalone multiplier and MAC.
module posit_product #(parameter bit SEGMENTED=1'b0) (
  input logic [15:0] a,b,
  output logic sign,is_zero,is_nar,
  output logic [23:0] significand_product,
  output logic signed [7:0] product_scale,
  output logic [3:0] segment_en
);
  logic sa,sb,za,zb,na,nb;
  logic signed [6:0] ea,eb;
  logic [11:0] ma,mb;
  posit_decode da (.bits(a),.sign(sa),.is_zero(za),.is_nar(na),
    .scale(ea),.significand(ma),.regime_k(),.exponent(),.fraction_width());
  posit_decode db (.bits(b),.sign(sb),.is_zero(zb),.is_nar(nb),
    .scale(eb),.significand(mb),.regime_k(),.exponent(),.fraction_width());
  assign sign=sa^sb;
  assign is_nar=na||nb;
  assign is_zero=!is_nar&&(za||zb);
  assign product_scale={ea[6],ea}+{eb[6],eb};
  significand_mult #(.SEGMENTED(SEGMENTED)) mult (
    .active(!(na||nb||za||zb)),.a(ma),.b(mb),
    .product(significand_product),.segment_en(segment_en));
endmodule
