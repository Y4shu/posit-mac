`timescale 1ns/1ps
// Eight stages: lead, normalize, pack, decode candidates, expand, midpoint,
// select, and signed output. Input at N produces output at N+7.
module posit_encode_pipelined #(
  parameter bit NUMERIC_RNE = 1'b1
) (
  input logic clk, rst, clear, valid,
  input logic sign, is_nar, in_overflow,
  input logic [255:0] magnitude,
  output logic [15:0] bits,
  output logic out_valid, out_nar, out_overflow
);
  typedef struct packed {
    logic valid, sign, nar, overflow, zero, above_range, low;
    logic [113:0] head;
    logic [14:0] floor_code, standard_code;
  } metadata_t;
  metadata_t meta [0:6];
  metadata_t incoming;
  wire lead_found;
  wire [7:0] lead_index;
  logic [255:0] magnitude_0, normalized_1;
  logic [7:0] lead_0;
  logic signed [8:0] scale_1;
  logic signed [6:0] k_comb;
  logic [5:0] shift_comb;
  logic [15:0] base_comb, stream_comb;
  logic sticky_comb, increment_comb;
  logic [14:0] floor_comb, standard_comb;
  wire [14:0] upper_code = meta[2].floor_code == 15'h7fff
                                      ? 15'h7fff : meta[2].floor_code+15'd1;
  wire [11:0] lower_sig, upper_sig;
  wire signed [6:0] lower_scale, upper_scale;
  logic [11:0] lower_sig_3, upper_sig_3;
  logic signed [6:0] lower_scale_3, upper_scale_3;
  logic [112:0] lower_value_4, upper_value_4;
  logic [113:0] midpoint_5;
  logic [14:0] selected_6;
  wire greater = meta[5].above_range || (meta[5].head > midpoint_5)
      || ((meta[5].head == midpoint_5) && meta[5].low);
  wire equal_midpoint = !meta[5].above_range && !meta[5].low && (meta[5].head == midpoint_5);

  posit_leading_one #(.WIDTH(256), .INDEX_W(8)) leading (
    .data(magnitude), .found(lead_found), .index(lead_index));
  posit_decode_fast lower_decoder (
    .bits({1'b0,meta[2].floor_code}), .sign(), .is_zero(), .is_nar(),
    .scale(lower_scale), .significand(lower_sig), .regime_k(), .exponent(), .fraction_width());
  posit_decode_fast upper_decoder (
    .bits({1'b0,upper_code}), .sign(), .is_zero(), .is_nar(),
    .scale(upper_scale), .significand(upper_sig), .regime_k(), .exponent(), .fraction_width());

  // All posit values are integral multiples of minpos=2^-56.
  function automatic [112:0] on_minpos_grid(input logic [11:0] sig,
                                         input logic signed [6:0] scale);
    logic signed [7:0] amount;
    logic [112:0] wide;
    begin
      amount = $signed({scale[6],scale}) + 8'sd45;
      wide = {101'b0,sig};
      if (amount >= 0) on_minpos_grid = wide << amount;
      else on_minpos_grid = wide >> (-amount);
    end
  endfunction

  always_comb begin
    incoming = '0;
    incoming.valid = valid;
    incoming.sign = sign;
    incoming.nar = is_nar;
    incoming.overflow = in_overflow;
    incoming.zero = !lead_found;
    // Midpoints on the 2^-112 quire grid are multiples of 2^55.
    incoming.head = magnitude[168:55];
    incoming.low = |magnitude[54:0];
    incoming.above_range = |magnitude[255:169];
  end

  always_comb begin
    k_comb = $signed(scale_1[8:2]);
    if (k_comb >= 0) begin
      base_comb = {2'b10,scale_1[1:0],normalized_1[254:243]};
      shift_comb = 6'(k_comb);
      stream_comb = $signed(base_comb) >>> shift_comb;
    end else begin
      base_comb = {2'b01,scale_1[1:0],normalized_1[254:243]};
      shift_comb = 6'(-k_comb-7'sd1);
      stream_comb = base_comb >> shift_comb;
    end
    sticky_comb = |normalized_1[242:0];
    if (shift_comb >= 16) sticky_comb = sticky_comb || (|base_comb);
    else sticky_comb = sticky_comb || (|(base_comb & ~(16'hffff << shift_comb)));
    floor_comb = stream_comb[15:1];
    increment_comb = stream_comb[0] && (sticky_comb || floor_comb[0]);
    standard_comb = floor_comb == 15'h7fff ? floor_comb
                                        : floor_comb+{14'b0,increment_comb};
    if (!meta[1].zero && standard_comb == 0) standard_comb = 15'd1;
  end

  always_ff @(posedge clk) begin
    // Invalid datapath values are ignored; only valid markers need flushing.
    magnitude_0 <= magnitude;
    lead_0 <= lead_index;
    meta[0] <= incoming;
    normalized_1 <= magnitude_0 << (8'd255-lead_0);
    scale_1 <= $signed({1'b0,lead_0})-9'sd112;
    for (int i = 1; i < 7; i++) meta[i] <= meta[i-1];
    meta[2].floor_code <= floor_comb;
    meta[2].standard_code <= standard_comb;
    lower_sig_3 <= lower_sig;
    upper_sig_3 <= upper_sig;
    lower_scale_3 <= lower_scale;
    upper_scale_3 <= upper_scale;
    lower_value_4 <= on_minpos_grid(lower_sig_3,lower_scale_3);
    upper_value_4 <= on_minpos_grid(upper_sig_3,upper_scale_3);
    midpoint_5 <= {1'b0,lower_value_4}+{1'b0,upper_value_4};
    if (NUMERIC_RNE) begin
      selected_6 <= meta[5].floor_code;
      if (meta[5].floor_code != 15'h7fff &&
          (greater || (equal_midpoint && meta[5].floor_code[0])))
        selected_6 <= meta[5].floor_code+15'd1;
    end else selected_6 <= meta[5].standard_code;

    if (rst || clear) begin
      for (int i = 0; i < 7; i++) meta[i].valid <= 1'b0;
      bits <= '0;
      out_valid <= 1'b0;
      out_nar <= 1'b0;
      out_overflow <= 1'b0;
    end else begin
      out_valid <= meta[6].valid;
      if (meta[6].valid) begin
        bits <= meta[6].sign ? -{1'b0,selected_6} : {1'b0,selected_6};
        if (meta[6].zero) bits <= 16'h0000;
        if (meta[6].nar) bits <= 16'h8000;
        out_nar <= meta[6].nar;
        out_overflow <= meta[6].overflow;
      end
    end
  end
endmodule
