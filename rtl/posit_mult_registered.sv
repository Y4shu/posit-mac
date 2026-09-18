`timescale 1ns/1ps
// Same register boundaries and valid latency for both architectures.
module posit_mult_registered #(
  parameter bit SEGMENTED=1'b0,
  parameter bit NUMERIC_RNE=1'b1
) (
  input logic clk,rst,valid,
  input logic [15:0] a,b,
  output logic [15:0] result,
  output logic out_valid
);
  logic [15:0] a_q,b_q,comb_result;
  logic valid_q;
  posit_multiplier #(.SEGMENTED(SEGMENTED),.NUMERIC_RNE(NUMERIC_RNE)) dut (
    .a(a_q),.b(b_q),.result(comb_result),.segment_en());
  always_ff @(posedge clk) begin
    if (rst) begin a_q<=0;b_q<=0;valid_q<=0;result<=0;out_valid<=0;end
    else begin a_q<=a;b_q<=b;valid_q<=valid;result<=comb_result;out_valid<=valid_q;end
  end
endmodule
