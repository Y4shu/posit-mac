`timescale 1ns/1ps
// Registered boundaries for full-MAC characterization.
// Request at N, quire update at N+1, registered result at N+2.
module posit_mac_registered #(
  parameter bit SEGMENTED = 1'b0,
  parameter bit NUMERIC_RNE = 1'b1
) (
  input  logic clk, rst, clear, valid, subtract,
  input  logic [15:0] a, b,
  output logic [15:0] result,
  output logic out_valid, nar, overflow
);
  logic [15:0] a_q, b_q, core_result;
  logic valid_q, subtract_q, commit_q;
  logic core_nar, core_overflow;

  (* keep_hierarchy = "yes" *)
  posit_mac #(.SEGMENTED(SEGMENTED), .NUMERIC_RNE(NUMERIC_RNE)) core (
    .clk(clk), .rst(rst), .clear(clear), .valid(valid_q),
    .subtract(subtract_q), .a(a_q), .b(b_q),
    .result(core_result), .quire(), .nar(core_nar),
    .overflow(core_overflow), .segment_en()
  );

  always_ff @(posedge clk) begin
    // Clear/reset flush both pending requests and pending result markers.
    if (rst || clear) begin
      a_q <= '0;
      b_q <= '0;
      valid_q <= 1'b0;
      subtract_q <= 1'b0;
      commit_q <= 1'b0;
      result <= '0;
      out_valid <= 1'b0;
      nar <= 1'b0;
      overflow <= 1'b0;
    end else begin
      a_q <= a;
      b_q <= b;
      valid_q <= valid;
      subtract_q <= subtract;
      commit_q <= valid_q;
      result <= core_result;
      nar <= core_nar;
      overflow <= core_overflow;
      out_valid <= commit_q;
    end
  end
endmodule
