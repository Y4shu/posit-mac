`timescale 1ns/1ps
// Exact products enter the quire without intermediate posit rounding.
// Result is combinational readout of registered quire, with no output handshake.
module posit_mac #(
  parameter bit SEGMENTED=1'b0,
  parameter bit NUMERIC_RNE=1'b1
) (
  input logic clk,rst,clear,valid,subtract,
  input logic [15:0] a,b,
  output logic [15:0] result,
  output logic signed [255:0] quire,
  output logic nar,overflow,
  output logic [3:0] segment_en
);
  logic sign,is_zero,is_nar;
  logic [23:0] product;
  logic signed [7:0] scale;
  logic [255:0] product_magnitude,quire_magnitude;
  posit_product #(.SEGMENTED(SEGMENTED)) prod (.a(a),.b(b),.sign(sign),
    .is_zero(is_zero),.is_nar(is_nar),.significand_product(product),
    .product_scale(scale),.segment_en(segment_en));
  product_align align (.significand_product(product),.product_scale(scale),
    .is_zero(is_zero),.is_nar(is_nar),.magnitude(product_magnitude));
  quire_accumulator acc (.clk(clk),.rst(rst),.clear(clear),.valid(valid),
    .product_sign(sign),.product_nar(is_nar),.subtract(subtract),
    .product_magnitude(product_magnitude),.quire(quire),.nar(nar),.overflow(overflow));
  assign quire_magnitude=quire[255]?(~quire+256'd1):quire;
  posit_encode #(.NUMERIC_RNE(NUMERIC_RNE)) enc (.sign(quire[255]),.is_nar(nar),
    .magnitude(quire_magnitude),.bits(result));
endmodule
