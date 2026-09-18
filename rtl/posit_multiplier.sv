`timescale 1ns/1ps
module posit_multiplier #(
  parameter bit SEGMENTED=1'b0,
  parameter bit NUMERIC_RNE=1'b1
) (
  input logic [15:0] a,b,
  output logic [15:0] result,
  output logic [3:0] segment_en
);
  logic sign,is_zero,is_nar;
  logic [23:0] product;
  logic signed [7:0] scale;
  logic [255:0] magnitude;
  posit_product #(.SEGMENTED(SEGMENTED)) prod (.a(a),.b(b),.sign(sign),
    .is_zero(is_zero),.is_nar(is_nar),.significand_product(product),
    .product_scale(scale),.segment_en(segment_en));
  product_align align (.significand_product(product),.product_scale(scale),
    .is_zero(is_zero),.is_nar(is_nar),.magnitude(magnitude));
  posit_encode #(.NUMERIC_RNE(NUMERIC_RNE)) enc (.sign(sign),.is_nar(is_nar),
    .magnitude(magnitude),.bits(result));
endmodule
