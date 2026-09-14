`timescale 1ns/1ps
// Product=P*2^(scale-22), quire units=2^-112: shift=scale+90.
// Right shifts discard only zeros for valid posit products.
module product_align (
  input logic [23:0] significand_product,
  input logic signed [7:0] product_scale,
  input logic is_zero,is_nar,
  output logic [255:0] magnitude
);
  integer shift_count;
  logic [255:0] wide_product;
  always_comb begin
    shift_count=int'($signed(product_scale))+90;
    wide_product={232'b0,significand_product};
    magnitude=0;
    if (!is_zero && !is_nar) begin
      if (shift_count>=0) magnitude=wide_product<<shift_count;
      else magnitude=wide_product>>(-shift_count);
    end
  end
endmodule
