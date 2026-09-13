`timescale 1ns/1ps
module significand_mult #(parameter bit SEGMENTED=1'b0) (
  input logic active,
  input logic [11:0] a,b,
  output logic [23:0] product,
  output logic [3:0] segment_en
);
  generate
    if (!SEGMENTED) begin : g_baseline
      assign product=a*b;
      assign segment_en={4{active}};
    end else begin : g_segmented
      logic [5:0] ax[0:3],bx[0:3];
      logic [11:0] pp[0:3];
      segment_enable enables (.active(active),.a(a),.b(b),.enable(segment_en));
      // Isolate BOTH multiplier inputs before multiplication.
      assign ax[0]=segment_en[0]?a[5:0]:6'b0;
      assign bx[0]=segment_en[0]?b[5:0]:6'b0;
      assign ax[1]=segment_en[1]?a[5:0]:6'b0;
      assign bx[1]=segment_en[1]?b[11:6]:6'b0;
      assign ax[2]=segment_en[2]?a[11:6]:6'b0;
      assign bx[2]=segment_en[2]?b[5:0]:6'b0;
      assign ax[3]=segment_en[3]?a[11:6]:6'b0;
      assign bx[3]=segment_en[3]?b[11:6]:6'b0;
      for (genvar j=0;j<4;j++) begin : g_partial
        assign pp[j]=ax[j]*bx[j];
      end
      // Widen before all shifts/additions; preserve all 24 result bits.
      assign product={12'b0,pp[0]}+({12'b0,pp[1]}<<6)
                    +({12'b0,pp[2]}<<6)+({12'b0,pp[3]}<<12);
    end
  endgenerate
endmodule
