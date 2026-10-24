`timescale 1ns/1ps
// Balanced tree. WIDTH must be a power of two.
module posit_leading_one #(
  parameter int WIDTH = 16,
  parameter int INDEX_W = $clog2(WIDTH)
) (
  input logic [WIDTH-1:0] data,
  output wire found,
  output wire [INDEX_W-1:0] index
);
  wire present [1:2*WIDTH-1];
  wire [INDEX_W-1:0] position [1:2*WIDTH-1];
  for (genvar i = 0; i < WIDTH; i++) begin : g_leaf
    assign present[WIDTH+i] = data[i];
    assign position[WIDTH+i] = INDEX_W'(i);
  end
  for (genvar i = 1; i < WIDTH; i++) begin : g_node
    assign present[i] = present[2*i] | present[2*i+1];
    assign position[i] = present[2*i+1] ? position[2*i+1] : position[2*i];
  end
  assign found = present[1];
  assign index = position[1];
endmodule
