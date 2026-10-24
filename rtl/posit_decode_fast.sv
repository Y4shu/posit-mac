`timescale 1ns/1ps
// Posit<16,2> decode with bounded-width arithmetic and balanced regime detection.
module posit_decode_fast (
  input logic [15:0] bits,
  output wire sign, is_zero, is_nar,
  output wire signed [6:0] scale,
  output wire [11:0] significand,
  output wire signed [4:0] regime_k,
  output wire [1:0] exponent,
  output wire [3:0] fraction_width
);
  wire [15:0] magnitude = bits[15] ? -bits : bits;
  wire regime_bit = magnitude[14];
  wire [15:0] changes = {1'b0, magnitude[14:0] ^ {15{regime_bit}}};
  wire has_change;
  wire [3:0] change_index;
  wire [3:0] run = has_change ? 4'd14-change_index : 4'd15;
  wire signed [4:0] k = regime_bit ? $signed({1'b0,run})-5'sd1
                                                   : -$signed({1'b0,run});
  wire [4:0] consumed = {1'b0,run}+5'd1;
  wire [14:0] payload = magnitude[14:0] << consumed;
  wire special = is_zero | is_nar;
  posit_leading_one regime_tree (.data(changes), .found(has_change), .index(change_index));
  assign sign = bits[15];
  assign is_zero = (bits == 16'h0000);
  assign is_nar = (bits == 16'h8000);
  assign regime_k = special ? 5'sd0 : k;
  assign exponent = special ? 2'b0 : payload[14:13];
  assign fraction_width = special ? 4'b0 : (run <= 4'd12 ? 4'd12-run : 4'd0);
  assign scale = special ? 7'sd0
      : $signed({k,2'b00}) + $signed({5'b0,payload[14:13]});
  assign significand = special ? 12'b0 : {1'b1,payload[12:2]};
endmodule
