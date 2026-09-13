`timescale 1ns/1ps
// Order [0..3] = LL,LH,HL,HH. Actual segment values determine necessity.
module segment_enable (
  input logic active,
  input logic [11:0] a,b,
  output logic [3:0] enable
);
  assign enable[0]=active && (|a[5:0]) && (|b[5:0]);
  assign enable[1]=active && (|a[5:0]) && (|b[11:6]);
  assign enable[2]=active && (|a[11:6]) && (|b[5:0]);
  assign enable[3]=active && (|a[11:6]) && (|b[11:6]);
endmodule
