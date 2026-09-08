`timescale 1ns/1ps
package posit_pkg;
  localparam int POSIT_W=16, ES=2, SIG_W=12, QUIRE_W=256, QUIRE_FRAC=112;
  localparam logic [15:0] POSIT_NAR=16'h8000;
  localparam logic [255:0] QUIRE_NAR={1'b1,255'b0};
endpackage
