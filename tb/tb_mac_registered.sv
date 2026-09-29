`timescale 1ns/1ps
module tb_mac_registered;
  logic clk;
  initial begin
    clk = 0;
    forever #5 clk = ~clk;
  end
  logic rst = 1, clear = 0, valid = 0, subtract = 0;
  logic [15:0] a = 0, b = 0;
  wire [15:0] results [0:3];
  wire [255:0] quires [0:3];
  wire [3:0] out_valid, nar, overflow;
  for (genvar s = 0; s < 2; s++) begin : g_seg
    for (genvar m = 0; m < 2; m++) begin : g_mode
      localparam int ID = s * 2 + m;
      posit_mac_registered #(.SEGMENTED(s == 1), .NUMERIC_RNE(m == 1)) dut (
        .clk(clk), .rst(rst), .clear(clear), .valid(valid), .subtract(subtract),
        .a(a), .b(b), .result(results[ID]), .out_valid(out_valid[ID]),
        .nar(nar[ID]), .overflow(overflow[ID])
      );
      assign quires[ID] = dut.core.acc.quire;
    end
  end

  logic acc_rst = 1, acc_valid = 0, acc_sign = 0;
  logic [255:0] acc_magnitude = 0;
  wire signed [255:0] acc_quire;
  wire acc_nar, acc_overflow;
  quire_accumulator acc_unit (
    .clk(clk), .rst(acc_rst), .clear(1'b0), .valid(acc_valid),
    .product_sign(acc_sign), .product_nar(1'b0), .subtract(1'b0),
    .product_magnitude(acc_magnitude), .quire(acc_quire),
    .nar(acc_nar), .overflow(acc_overflow)
  );

  integer fd, fields, count;
  logic row_rst, row_clear, row_valid, row_subtract;
  logic [15:0] row_a, row_b, expected_2022, expected_rne, expected_result;
  logic [255:0] expected_quire;
  logic expected_nar, expected_overflow, expected_valid;
  string vector_path;
  initial begin
    if (!$value$plusargs("VECTORS=%s", vector_path))
      vector_path = "mac_registered_vectors.txt";
    fd = $fopen(vector_path, "r");
    if (fd == 0) $fatal(1, "Cannot open vectors: %s", vector_path);
    count = 0;
    while (!$feof(fd)) begin
      fields = $fscanf(fd, "%h %h %h %h %h %h %h %h %h %h %h %h\n",
        row_rst, row_clear, row_valid, row_subtract, row_a, row_b,
        expected_quire, expected_2022, expected_rne,
        expected_nar, expected_overflow, expected_valid);
      if (fields <= 0 && $feof(fd)) break;
      if (fields != 12) $fatal(1, "Malformed vector row %0d: %0d fields", count, fields);
      @(negedge clk);
      rst = row_rst; clear = row_clear; valid = row_valid;
      subtract = row_subtract; a = row_a; b = row_b;
      @(posedge clk); #1;
      for (int i = 0; i < 4; i++) begin
        expected_result = (i % 2 == 1) ? expected_rne : expected_2022;
        if (quires[i] !== expected_quire)
          $fatal(1, "Quire mismatch cycle=%0d configuration=%0d", count, i);
        if (results[i] !== expected_result || out_valid[i] !== expected_valid ||
            nar[i] !== expected_nar || overflow[i] !== expected_overflow)
          $fatal(1, "Output mismatch cycle=%0d configuration=%0d result=%h expected=%h valid=%b expected_valid=%b",
            count, i, results[i], expected_result, out_valid[i], expected_valid);
      end
      count++;
    end
    $fclose(fd);
    if (count < 800) $fatal(1, "Vector stream is incomplete");
    $display("PASS registered MAC: %0d cycles, baseline/segmented, both rounding modes", count);

    // Seed accumulator boundaries through its public magnitude input.
    for (int sign_case = 0; sign_case < 2; sign_case++) begin
      @(negedge clk); acc_rst = 1; acc_valid = 0;
      @(posedge clk); #1;
      @(negedge clk);
      acc_rst = 0; acc_valid = 1; acc_sign = (sign_case == 1);
      acc_magnitude = {1'b0, {255{1'b1}}};
      @(posedge clk); #1;
      if (acc_nar || acc_overflow) $fatal(1, "Premature accumulator overflow");
      @(negedge clk); acc_magnitude = 1;
      @(posedge clk); #1;
      if (!acc_nar || !acc_overflow || acc_quire !== {1'b1, 255'b0})
        $fatal(1, "Accumulator overflow/reserved NaR failed");
      @(negedge clk); acc_valid = 0;
      @(posedge clk); #1;
      if (!acc_overflow) $fatal(1, "Accumulator overflow did not remain sticky");
    end
    $display("PASS accumulator: positive/negative overflow and sticky flags");
    $display("MAC REGISTERED TESTS PASSED");
    $finish;
  end
  initial begin
    #100000;
    $fatal(1, "Registered MAC test timeout");
  end
endmodule
