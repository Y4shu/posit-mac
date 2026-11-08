`timescale 1ns/1ps
// Request N, quire update N+5, result N+14. One request per cycle.
module posit_mac_pipelined #(
  parameter bit SEGMENTED = 1'b0,
  parameter bit NUMERIC_RNE = 1'b1
) (
  input logic clk, rst, clear, valid, subtract,
  input logic [15:0] a, b,
  output wire [15:0] result,
  output wire out_valid, nar, overflow
);
  logic [15:0] a_q, b_q;
  logic [4:0] valid_pipe;
  logic subtract_0;
  wire sign_a, sign_b, zero_a, zero_b, nar_a, nar_b;
  wire signed [6:0] scale_a, scale_b;
  wire [11:0] sig_a, sig_b;
  logic [11:0] a_1, b_1;
  logic signed [7:0] scale_1, scale_2;
  logic sign_1, sign_2, sign_3, zero_1, zero_2, nar_1, nar_2, nar_3, nar_4;
  wire [23:0] multiply_comb;
  logic [23:0] product_2;
  wire [255:0] aligned_comb;
  logic [255:0] aligned_3;
  logic signed [255:0] term_4;
  wire signed [255:0] quire_state;
  wire quire_nar, quire_overflow;
  logic committed_5, magnitude_valid_6, magnitude_sign_6, magnitude_nar_6, magnitude_overflow_6;
  logic [255:0] magnitude_6;

  posit_decode_fast decode_a (
    .bits(a_q), .sign(sign_a), .is_zero(zero_a), .is_nar(nar_a),
    .scale(scale_a), .significand(sig_a), .regime_k(), .exponent(), .fraction_width());
  posit_decode_fast decode_b (
    .bits(b_q), .sign(sign_b), .is_zero(zero_b), .is_nar(nar_b),
    .scale(scale_b), .significand(sig_b), .regime_k(), .exponent(), .fraction_width());
  significand_mult #(.SEGMENTED(SEGMENTED)) mult (
    .active(!zero_1 && !nar_1), .a(a_1), .b(b_1), .product(multiply_comb), .segment_en());
  product_align align (
    .significand_product(product_2), .product_scale(scale_2),
    .is_zero(zero_2), .is_nar(nar_2), .magnitude(aligned_comb));
  quire_accumulator_term acc (
    .clk(clk), .rst(rst), .clear(clear), .valid(valid_pipe[4]),
    .term_nar(nar_4), .term(term_4), .quire(quire_state),
    .nar(quire_nar), .overflow(quire_overflow));
  posit_encode_pipelined #(.NUMERIC_RNE(NUMERIC_RNE)) enc (
    .clk(clk), .rst(rst), .clear(clear), .valid(magnitude_valid_6),
    .sign(magnitude_sign_6), .is_nar(magnitude_nar_6), .in_overflow(magnitude_overflow_6),
    .magnitude(magnitude_6), .bits(result), .out_valid(out_valid),
    .out_nar(nar), .out_overflow(overflow));

  always_ff @(posedge clk) begin
    a_q <= a;
    b_q <= b;
    subtract_0 <= subtract;
    a_1 <= sig_a;
    b_1 <= sig_b;
    scale_1 <= $signed({scale_a[6],scale_a})+$signed({scale_b[6],scale_b});
    sign_1 <= sign_a ^ sign_b ^ subtract_0;
    zero_1 <= zero_a || zero_b;
    nar_1 <= nar_a || nar_b;
    product_2 <= multiply_comb;
    scale_2 <= scale_1;
    sign_2 <= sign_1;
    zero_2 <= zero_1;
    nar_2 <= nar_1;
    aligned_3 <= aligned_comb;
    sign_3 <= sign_2;
    nar_3 <= nar_2;
    term_4 <= sign_3 ? -$signed(aligned_3) : $signed(aligned_3);
    nar_4 <= nar_3;
    magnitude_6 <= quire_state[255] ? -quire_state : quire_state;
    magnitude_sign_6 <= quire_state[255];
    magnitude_nar_6 <= quire_nar;
    magnitude_overflow_6 <= quire_overflow;
    if (rst || clear) begin
      valid_pipe <= '0;
      committed_5 <= 1'b0;
      magnitude_valid_6 <= 1'b0;
    end else begin
      valid_pipe <= {valid_pipe[3:0],valid};
      committed_5 <= valid_pipe[4];
      magnitude_valid_6 <= committed_5;
    end
  end
endmodule
