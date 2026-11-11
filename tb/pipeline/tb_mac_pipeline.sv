`timescale 1ns/1ps
module tb_mac_pipeline;
  logic clk;
  initial begin clk = 0; forever #5 clk = ~clk; end
  logic decoder_done, encoder_done, mac_done, accumulator_done;

  logic [15:0] decode_bits;
  wire ds, dz, dn;
  wire signed [6:0] de;
  wire [11:0] dm;
  wire signed [4:0] dk;
  wire [1:0] dx;
  wire [3:0] df;
  posit_decode_fast decoder (.bits(decode_bits), .sign(ds), .is_zero(dz), .is_nar(dn),
    .scale(de), .significand(dm), .regime_k(dk), .exponent(dx), .fraction_width(df));
  initial begin : decoder_test
    integer fd, count, fields;
    logic es, ez, en;
    logic [6:0] ee;
    logic [11:0] em;
    logic [4:0] ek;
    logic [1:0] ex;
    logic [3:0] ef;
    decoder_done = 0; decode_bits = 0; count = 0;
    fd = $fopen("decode.txt", "r");
    if (fd == 0) $fatal(1, "Missing decode.txt");
    while (!$feof(fd)) begin
      fields = $fscanf(fd, "%h %h %h %h %h %h %h %h %h\n",
        decode_bits, es, ez, en, ee, em, ek, ex, ef);
      if (fields <= 0 && $feof(fd)) break;
      if (fields != 9) $fatal(1, "Malformed decode vector");
      #1;
      if ({ds,dz,dn,de,dm,dk,dx,df} !== {es,ez,en,ee,em,ek,ex,ef})
        $fatal(1, "Fast decoder mismatch: %h", decode_bits);
      count++;
    end
    $fclose(fd);
    if (count != 65536) $fatal(1, "Incomplete decode coverage");
    $display("PASS fast decoder: %0d encodings", count);
    decoder_done = 1;
  end

  logic er, ec, ev, esign, enar, eoverflow;
  logic [255:0] emag;
  wire [15:0] ebits [0:1];
  wire [1:0] evalid, enars, eoverflows;
  for (genvar m = 0; m < 2; m++) begin : g_encoder
    posit_encode_pipelined #(.NUMERIC_RNE(m == 1)) dut (
      .clk(clk), .rst(er), .clear(ec), .valid(ev), .sign(esign),
      .is_nar(enar), .in_overflow(eoverflow), .magnitude(emag),
      .bits(ebits[m]), .out_valid(evalid[m]), .out_nar(enars[m]), .out_overflow(eoverflows[m]));
  end
  initial begin : encoder_test
    integer fd, fields, count;
    logic row_sign, row_nar;
    logic [255:0] row_mag;
    logic [15:0] row_rne, row_2022;
    logic [15:0] expected_rne [0:7];
    logic [15:0] expected_2022 [0:7];
    logic [7:0] expected_valid, expected_nar;
    encoder_done = 0; er = 1; ec = 0; ev = 0; esign = 0; enar = 0; eoverflow = 0; emag = 0;
    expected_valid = 0; expected_nar = 0; count = 0;
    for (int j = 0; j < 8; j++) begin expected_rne[j] = 0; expected_2022[j] = 0; end
    fd = $fopen("encode.txt", "r");
    if (fd == 0) $fatal(1, "Missing encode.txt");
    while (!$feof(fd)) begin
      fields = $fscanf(fd, "%h %h %h %h %h\n", row_sign, row_nar, row_mag, row_rne, row_2022);
      if (fields <= 0 && $feof(fd)) break;
      if (fields != 5) $fatal(1, "Malformed encoder vector");
      @(negedge clk); er = 0; ev = 1; esign = row_sign; enar = row_nar; emag = row_mag;
      @(posedge clk); #1;
      for (int j = 7; j > 0; j--) begin
        expected_rne[j] = expected_rne[j-1]; expected_2022[j] = expected_2022[j-1];
      end
      expected_rne[0] = row_rne; expected_2022[0] = row_2022;
      expected_valid = {expected_valid[6:0],1'b1};
      expected_nar = {expected_nar[6:0],row_nar};
      if (evalid !== {2{expected_valid[7]}}) $fatal(1, "Encoder valid mismatch at %0d", count);
      if (expected_valid[7] && (ebits[0] !== expected_2022[7] || ebits[1] !== expected_rne[7]))
        $fatal(1, "Encoder mismatch at %0d: got %h/%h expected %h/%h", count,
          ebits[0], ebits[1], expected_2022[7], expected_rne[7]);
      if (expected_valid[7] && (enars !== {2{expected_nar[7]}} || eoverflows !== 0))
        $fatal(1, "Encoder flag mismatch");
      count++;
    end
    $fclose(fd);
    repeat (8) begin
      @(negedge clk); ev = 0;
      @(posedge clk); #1;
      for (int j = 7; j > 0; j--) begin
        expected_rne[j] = expected_rne[j-1]; expected_2022[j] = expected_2022[j-1];
      end
      expected_valid = {expected_valid[6:0],1'b0};
      expected_nar = {expected_nar[6:0],1'b0};
      if (evalid !== {2{expected_valid[7]}}) $fatal(1, "Encoder drain valid mismatch");
      if (expected_valid[7] && (ebits[0] !== expected_2022[7] || ebits[1] !== expected_rne[7]))
        $fatal(1, "Encoder drain mismatch");
      if (expected_valid[7] && enars !== {2{expected_nar[7]}}) $fatal(1, "Encoder drain flags");
    end
    if (count < 200000) $fatal(1, "Incomplete encoder coverage");
    $display("PASS pipelined encoder: %0d cases, both rounding modes", count);
    // A poisoned overflow snapshot must retain its aligned flags.
    for (int i = 0; i < 8; i++) begin
      @(negedge clk); ev = (i == 0); enar = 1; eoverflow = 1; emag = 0;
      @(posedge clk); #1;
      if (i < 7 && evalid !== 0) $fatal(1, "Early encoder overflow response");
      if (i == 7 && (evalid !== 2'b11 || enars !== 2'b11 || eoverflows !== 2'b11 ||
          ebits[0] !== 16'h8000 || ebits[1] !== 16'h8000))
        $fatal(1, "Encoder overflow flags are misaligned");
    end
    // Clear discards a flagged request already inside the converter.
    @(negedge clk); ev = 1;
    @(posedge clk); #1;
    @(negedge clk); ec = 1;
    @(posedge clk); #1;
    if (evalid !== 0 || enars !== 0 || eoverflows !== 0 || ebits[0] !== 0 || ebits[1] !== 0)
      $fatal(1, "Encoder clear did not zero outputs");
    repeat (9) begin
      @(negedge clk); ec = 0; ev = 0;
      @(posedge clk); #1;
      if (evalid !== 0) $fatal(1, "Encoder clear leaked a stale response");
    end
    $display("PASS converter overflow flags and clear flushing");
    encoder_done = 1;
  end

  logic mr, mc, mv, ms;
  logic [15:0] ma, mb;
  wire [15:0] results [0:3];
  wire [255:0] quires [0:3];
  wire [3:0] valids, nars, overflows;
  for (genvar s = 0; s < 2; s++) begin : g_mac_seg
    for (genvar m = 0; m < 2; m++) begin : g_mac_mode
      localparam int ID = s*2+m;
      posit_mac_pipelined #(.SEGMENTED(s == 1), .NUMERIC_RNE(m == 1)) dut (
        .clk(clk), .rst(mr), .clear(mc), .valid(mv), .subtract(ms), .a(ma), .b(mb),
        .result(results[ID]), .out_valid(valids[ID]), .nar(nars[ID]), .overflow(overflows[ID]));
      assign quires[ID] = dut.acc.quire;
    end
  end
  initial begin : mac_test
    integer fd, fields, count;
    logic rr, rc, rv, rs, rn, ro, rout;
    logic [15:0] ra, rb, r2022, rrne;
    logic [255:0] rq;
    mac_done = 0; mr = 1; mc = 0; mv = 0; ms = 0; ma = 0; mb = 0; count = 0;
    fd = $fopen("mac.txt", "r");
    if (fd == 0) $fatal(1, "Missing mac.txt");
    while (!$feof(fd)) begin
      fields = $fscanf(fd, "%h %h %h %h %h %h %h %h %h %h %h %h\n",
        rr,rc,rv,rs,ra,rb,rq,r2022,rrne,rn,ro,rout);
      if (fields <= 0 && $feof(fd)) break;
      if (fields != 12) $fatal(1, "Malformed MAC vector");
      @(negedge clk); mr = rr; mc = rc; mv = rv; ms = rs; ma = ra; mb = rb;
      @(posedge clk); #1;
      for (int i = 0; i < 4; i++) begin
        if (quires[i] !== rq) $fatal(1, "MAC quire mismatch cycle=%0d configuration=%0d", count, i);
        if (results[i] !== (i%2 == 1 ? rrne : r2022) ||
            valids[i] !== rout || nars[i] !== rn || overflows[i] !== ro)
          $fatal(1, "MAC output mismatch cycle=%0d configuration=%0d result=%h valid=%b expected_valid=%b",
            count, i, results[i], valids[i], rout);
      end
      count++;
    end
    $fclose(fd);
    if (count < 2000) $fatal(1, "Incomplete MAC coverage");
    $display("PASS pipelined MAC: %0d cycles, four configurations, all flush positions", count);
    mac_done = 1;
  end

  logic ar, ac, av, an;
  logic signed [255:0] at;
  wire signed [255:0] aq;
  wire an_out, ao;
  quire_accumulator_term term_acc (.clk(clk), .rst(ar), .clear(ac), .valid(av),
    .term_nar(an), .term(at), .quire(aq), .nar(an_out), .overflow(ao));
  initial begin : accumulator_test
    integer fd, fields, count;
    logic rr, rc, rv, rn, en, eo;
    logic [255:0] rt, eq;
    accumulator_done = 0; ar = 1; ac = 0; av = 0; an = 0; at = 0; count = 0;
    fd = $fopen("terms.txt", "r");
    if (fd == 0) $fatal(1, "Missing terms.txt");
    while (!$feof(fd)) begin
      fields = $fscanf(fd, "%h %h %h %h %h %h %h %h\n", rr,rc,rv,rn,rt,eq,en,eo);
      if (fields <= 0 && $feof(fd)) break;
      if (fields != 8) $fatal(1, "Malformed term vector");
      @(negedge clk); ar = rr; ac = rc; av = rv; an = rn; at = $signed(rt);
      @(posedge clk); #1;
      if (aq !== eq || an_out !== en || ao !== eo) $fatal(1, "Signed-term accumulator mismatch cycle=%0d", count);
      count++;
    end
    $fclose(fd);
    $display("PASS signed-term accumulator: %0d cases", count);
    accumulator_done = 1;
  end

  initial begin
    wait (decoder_done && encoder_done && mac_done && accumulator_done);
    $display("MAC PIPELINE V2 TESTS PASSED");
    $finish;
  end
  initial begin #5000000; $fatal(1, "Pipeline regression timeout"); end
endmodule
