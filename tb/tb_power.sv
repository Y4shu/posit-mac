`timescale 1ns/1ps
module tb_power #(
  parameter bit SEGMENTED=0,
  parameter bit NUMERIC_RNE=1,
  parameter realtime CLOCK_PERIOD=100.0
);
  logic clk,rst,valid;
  logic [15:0] a,b;
  wire [15:0] result;
  wire out_valid;
`ifdef POST_IMPL
  posit_mult_registered dut (.clk(clk),.rst(rst),.valid(valid),.a(a),.b(b),.result(result),.out_valid(out_valid));
`else
  posit_mult_registered #(.SEGMENTED(SEGMENTED),.NUMERIC_RNE(NUMERIC_RNE)) dut (
    .clk(clk),.rst(rst),.valid(valid),.a(a),.b(b),.result(result),.out_valid(out_valid));
`endif
  initial clk=0;
  always #(CLOCK_PERIOD/2) clk=~clk;
  integer fd,rc,count;
  string vector_file;
  logic [15:0] expected_rne,expected_std,pending;
  logic pending_valid,capture_active,finished;
  initial begin
    rst=1;valid=0;a=0;b=0;pending=0;pending_valid=0;capture_active=0;finished=0;
    if (!$value$plusargs("VECTORS=%s",vector_file)) vector_file="vectors/power_uniform.txt";
    fd=$fopen(vector_file,"r");if (fd==0) $fatal(1,"missing workload %s",vector_file);
    #200;repeat(20) @(negedge clk);
    rst=0;capture_active=1;count=0;
    while (!$feof(fd)) begin
      rc=$fscanf(fd,"%h %h %h %h %h\n",a,b,expected_rne,expected_std,valid);
      if (rc!=5) $fatal(1,"malformed workload");
      @(posedge clk);#(CLOCK_PERIOD/4);
      if (result!==pending || out_valid!==pending_valid)
        $fatal(1,"power scoreboard cycle=%0d got=%h exp=%h",count,result,pending);
      pending=NUMERIC_RNE?expected_rne:expected_std;pending_valid=valid;count++;
      @(negedge clk);
    end
    valid=0;@(posedge clk);#(CLOCK_PERIOD/4);
    if (result!==pending || out_valid!==pending_valid) $fatal(1,"power flush");
    capture_active=0;finished=1;$fclose(fd);
    $display("POWER WORKLOAD PASSED %0d cycles",count);
    `ifdef VERILATOR
      $finish;
    `endif
  end
endmodule
