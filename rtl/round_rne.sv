`timescale 1ns/1ps
// Serialized posit stream rounding. See specification for threshold semantics.
module round_rne (
  input logic [14:0] retained,
  input logic guard_bit,sticky_bit,
  output logic [14:0] rounded
);
  logic increment;
  assign increment=guard_bit&&(sticky_bit||retained[0]);
  assign rounded=(retained==15'h7fff)?retained:retained+{14'b0,increment};
endmodule
