`timescale 1ns/1ps
// Synchronous active-high reset. Priority reset > clear > valid > hold.
// Overflow and NaR poison state until clear/reset. Reserved negative extreme=NaR.
module quire_accumulator (
  input logic clk,rst,clear,valid,
  input logic product_sign,product_nar,subtract,
  input logic [255:0] product_magnitude,
  output logic signed [255:0] quire,
  output logic nar,overflow
);
  import posit_pkg::*;
  logic signed [256:0] term,sum;
  logic effective_sign;
  localparam logic signed [256:0] MAX_Q={2'b00,{255{1'b1}}};
  localparam logic signed [256:0] MIN_Q=-MAX_Q;
  always_comb begin
    effective_sign=product_sign^subtract;
    term=$signed({1'b0,product_magnitude});
    if (effective_sign) term=-term;
    sum=$signed({quire[255],quire})+term;
  end
  always_ff @(posedge clk) begin
    if (rst || clear) begin quire<='0;nar<=0;overflow<=0;end
    else if (valid && !nar) begin
      if (product_nar) begin quire<=QUIRE_NAR;nar<=1;end
      else if (sum>MAX_Q || sum<MIN_Q) begin quire<=QUIRE_NAR;nar<=1;overflow<=1;end
      else quire<=sum[255:0];
    end
  end
endmodule
