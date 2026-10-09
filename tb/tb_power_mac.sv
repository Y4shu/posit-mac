`timescale 1ns/1ps
module tb_power_mac #(
  parameter bit SEGMENTED=0,
  parameter bit NUMERIC_RNE=1,
  parameter realtime CLOCK_PERIOD=100.0
);
  logic clk,rst,valid,clear,subtract;
  logic [15:0] a,b;
  wire [15:0] result;
  wire signed [255:0] quire;
  wire nar,overflow;
`ifdef POST_IMPL
  posit_mac dut (.clk(clk),.rst(rst),.clear(clear),.valid(valid),.subtract(subtract),
    .a(a),.b(b),.result(result),.quire(quire),.nar(nar),.overflow(overflow),.segment_en());
`else
  posit_mac #(.SEGMENTED(SEGMENTED),.NUMERIC_RNE(NUMERIC_RNE)) dut (
    .clk(clk),.rst(rst),.clear(clear),.valid(valid),.subtract(subtract),
    .a(a),.b(b),.result(result),.quire(quire),.nar(nar),.overflow(overflow),.segment_en());
`endif
  initial clk=0;
  always #(CLOCK_PERIOD/2) clk=~clk;
  integer fd,rc,count;
  string vector_file;
  logic [15:0] expected_rne,expected_std;
  logic [255:0] expected_quire;
  logic expected_nar,expected_overflow,capture_active,finished;
  initial begin
    rst=1;valid=0;clear=0;subtract=0;a=0;b=0;capture_active=0;finished=0;
    if (!$value$plusargs("VECTORS=%s",vector_file)) vector_file="vectors/power_mac_uniform.txt";
    fd=$fopen(vector_file,"r");if (fd==0) $fatal(1,"missing MAC workload %s",vector_file);
    #200;repeat(20) @(negedge clk);
    rst=0;capture_active=1;count=0;
    while (!$feof(fd)) begin
      rc=$fscanf(fd,"%h %h %h %h %h %h %h %h %h %h\n",a,b,valid,clear,subtract,
                  expected_quire,expected_nar,expected_overflow,expected_rne,expected_std);
      if (rc!=10) $fatal(1,"malformed MAC workload");
      @(posedge clk);#(CLOCK_PERIOD/4);
      if ($unsigned(quire)!==expected_quire || nar!==expected_nar || overflow!==expected_overflow ||
          result!==(NUMERIC_RNE?expected_rne:expected_std)) $fatal(1,"MAC power scoreboard cycle=%0d",count);
      count++;@(negedge clk);
    end
    valid=0;clear=0;capture_active=0;finished=1;$fclose(fd);
    $display("MAC POWER WORKLOAD PASSED %0d cycles",count);
    `ifdef VERILATOR
      $finish;
    `endif
  end
endmodule
