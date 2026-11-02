`timescale 1ns/1ps
// Registered signed term in quire units. No extra feedback pipeline stage.
module quire_accumulator_term (
  input logic clk, rst, clear, valid, term_nar,
  input logic signed [255:0] term,
  output logic signed [255:0] quire,
  output logic nar, overflow
);
  localparam logic [255:0] NAR = {1'b1,255'b0};
  wire signed [256:0] sum = $signed({quire[255],quire}) + $signed({term[255],term});
  wire outside_finite = (sum[256] != sum[255]) || (sum[255:0] == NAR);
  always_ff @(posedge clk) begin
    if (rst || clear) begin
      quire <= '0;
      nar <= 1'b0;
      overflow <= 1'b0;
    end else if (valid && !nar) begin
      if (term_nar) begin
        quire <= NAR;
        nar <= 1'b1;
      end else if (outside_finite) begin
        quire <= NAR;
        nar <= 1'b1;
        overflow <= 1'b1;
      end else begin
        quire <= sum[255:0];
      end
    end
  end
endmodule
