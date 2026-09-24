`timescale 1ns/1ps
module tb_all;
  logic [15:0] d_bits;
  logic d_sign,d_zero,d_nar;
  logic signed [6:0] d_scale;
  logic [11:0] d_sig;
  logic signed [4:0] d_k;
  logic [1:0] d_exp;
  logic [3:0] d_fw;
  posit_decode decoder (.bits(d_bits),.sign(d_sign),.is_zero(d_zero),.is_nar(d_nar),
    .scale(d_scale),.significand(d_sig),.regime_k(d_k),.exponent(d_exp),.fraction_width(d_fw));
  logic [15:0] a,b,m0,m1,m2,m3;
  posit_multiplier #(.SEGMENTED(0),.NUMERIC_RNE(1)) mul0 (.a(a),.b(b),.result(m0),.segment_en());
  posit_multiplier #(.SEGMENTED(1),.NUMERIC_RNE(1)) mul1 (.a(a),.b(b),.result(m1),.segment_en());
  posit_multiplier #(.SEGMENTED(0),.NUMERIC_RNE(0)) mul2 (.a(a),.b(b),.result(m2),.segment_en());
  posit_multiplier #(.SEGMENTED(1),.NUMERIC_RNE(0)) mul3 (.a(a),.b(b),.result(m3),.segment_en());
  logic p_sign,p_zero,p_nar;
  logic [23:0] p_sig;
  logic signed [7:0] p_scale;
  logic [255:0] aligned;
  posit_product #(.SEGMENTED(1)) prod (.a(a),.b(b),.sign(p_sign),.is_zero(p_zero),
    .is_nar(p_nar),.significand_product(p_sig),.product_scale(p_scale),.segment_en());
  product_align palign (.significand_product(p_sig),.product_scale(p_scale),
    .is_zero(p_zero),.is_nar(p_nar),.magnitude(aligned));
  logic e_sign,e_nar;
  logic [255:0] e_mag;
  logic [15:0] e0,e1;
  posit_encode #(.NUMERIC_RNE(1)) enc0 (.sign(e_sign),.is_nar(e_nar),.magnitude(e_mag),.bits(e0));
  posit_encode #(.NUMERIC_RNE(0)) enc1 (.sign(e_sign),.is_nar(e_nar),.magnitude(e_mag),.bits(e1));
  logic clk;
  initial clk=0;
  always #5 clk=~clk;
  logic rst,clear,valid,subtract;
  logic [15:0] ma,mb;
  wire [15:0] mr[0:3];
  wire signed [255:0] mq[0:3];
  wire mn[0:3],mo[0:3];
  for (genvar j=0;j<4;j++) begin : g_mac
    posit_mac #(.SEGMENTED(1'(j%2)),.NUMERIC_RNE(j<2)) dut (
      .clk(clk),.rst(rst),.clear(clear),.valid(valid),.subtract(subtract),
      .a(ma),.b(mb),.result(mr[j]),.quire(mq[j]),.nar(mn[j]),.overflow(mo[j]),.segment_en());
  end
  logic acc_rst,acc_clear,acc_valid,acc_sign,acc_sub,acc_pnar;
  logic [255:0] acc_mag;
  logic signed [255:0] acc_q;
  logic acc_nar,acc_ov;
  quire_accumulator acc_unit (.clk(clk),.rst(acc_rst),.clear(acc_clear),.valid(acc_valid),
    .product_sign(acc_sign),.product_nar(acc_pnar),.subtract(acc_sub),
    .product_magnitude(acc_mag),.quire(acc_q),.nar(acc_nar),.overflow(acc_ov));
  logic reg_rst,reg_valid;
  logic [15:0] reg_a,reg_b,reg_r0,reg_r1;
  logic reg_v0,reg_v1;
  posit_mult_registered #(.SEGMENTED(0)) reg0 (.clk(clk),.rst(reg_rst),.valid(reg_valid),
    .a(reg_a),.b(reg_b),.result(reg_r0),.out_valid(reg_v0));
  posit_mult_registered #(.SEGMENTED(1)) reg1 (.clk(clk),.rst(reg_rst),.valid(reg_valid),
    .a(reg_a),.b(reg_b),.result(reg_r1),.out_valid(reg_v1));
  integer fd,rc,count,j;
  logic [15:0] eu,ex0,ex1;
  logic es,ez,en,eov;
  logic [6:0] esc;
  logic [11:0] em;
  logic [4:0] ek;
  logic [1:0] ee;
  logic [3:0] ef;
  logic [255:0] eq,ep;
  logic [15:0] pending_result;
  logic pending_valid;
  initial begin
    d_bits=0;a=0;b=0;e_sign=0;e_nar=0;e_mag=0;
    rst=1;clear=0;valid=0;subtract=0;ma=0;mb=0;
    acc_rst=1;acc_clear=0;acc_valid=0;acc_sign=0;acc_sub=0;acc_pnar=0;acc_mag=0;
    reg_rst=1;reg_valid=0;reg_a=0;reg_b=0;
    fd=$fopen("vectors/decode.txt","r");if (fd==0) $fatal(1,"missing decoder vectors");count=0;
    while (!$feof(fd)) begin
      rc=$fscanf(fd,"%h %h %h %h %h %h %h %h %h\n",eu,es,ez,en,esc,em,ek,ee,ef);
      if (rc!=9) $fatal(1,"malformed decoder vector");
      d_bits=eu;#1;
      if ({d_sign,d_zero,d_nar,d_scale,d_sig,d_k,d_exp,d_fw}!=={es,ez,en,esc,em,ek,ee,ef})
        $fatal(1,"decode mismatch u=%h",eu);
      count++;
    end
    $fclose(fd);$display("PASS decoder %0d",count);$fflush();
    fd=$fopen("vectors/encode.txt","r");if (fd==0) $fatal(1,"missing encoder vectors");count=0;
    while (!$feof(fd)) begin
      rc=$fscanf(fd,"%h %h %h %h %h\n",e_sign,e_nar,e_mag,ex0,ex1);
      if (rc!=5) $fatal(1,"malformed encoder vector");#1;
      if (e0!==ex0 || e1!==ex1) $fatal(1,"encode mismatch mag=%h got=%h/%h exp=%h/%h",e_mag,e0,e1,ex0,ex1);
      count++;
    end
    $fclose(fd);$display("PASS encoder %0d both rounding modes",count);$fflush();
    fd=$fopen("vectors/multiply.txt","r");if (fd==0) $fatal(1,"missing multiply vectors");count=0;
    while (!$feof(fd)) begin
      rc=$fscanf(fd,"%h %h %h %h %h\n",a,b,ex0,ex1,ep);
      if (rc!=5) $fatal(1,"malformed multiply vector");#1;
      if (m0!==ex0 || m1!==ex0 || m2!==ex1 || m3!==ex1 || aligned!==ep)
        $fatal(1,"multiply mismatch a=%h b=%h got=%h/%h/%h/%h exp=%h/%h",a,b,m0,m1,m2,m3,ex0,ex1);
      count++;
    end
    $fclose(fd);$display("PASS multiplier %0d baseline/segmented, both modes, exact alignment",count);$fflush();
    fd=$fopen("vectors/mac.txt","r");if (fd==0) $fatal(1,"missing MAC vectors");count=0;
    while (!$feof(fd)) begin
      @(negedge clk);
      rc=$fscanf(fd,"%h %h %h %h %h %h %h %h %h %h %h\n",rst,clear,valid,subtract,ma,mb,eq,en,eov,ex0,ex1);
      if (rc!=11) $fatal(1,"malformed MAC vector");
      @(posedge clk);#1;
      for (j=0;j<4;j++) begin
        if (mq[j]!==eq || mn[j]!==en || mo[j]!==eov || mr[j]!==((j<2)?ex0:ex1))
          $fatal(1,"MAC mismatch cycle=%0d variant=%0d got=%h exp=%h",count,j,mr[j],(j<2)?ex0:ex1);
      end
      count++;
    end
    $fclose(fd);$display("PASS MAC %0d cycles four configurations",count);$fflush();
    for (j=0;j<2;j++) begin
      @(negedge clk);acc_rst=1;acc_valid=0;
      @(posedge clk);#1;
      @(negedge clk);acc_rst=0;acc_valid=1;acc_sign=1'(j);acc_mag={1'b0,{255{1'b1}}};
      @(posedge clk);#1;
      if (acc_nar || acc_ov) $fatal(1,"premature overflow");
      @(negedge clk);acc_mag=1;
      @(posedge clk);#1;
      if (!acc_nar || !acc_ov || acc_q!=={1'b1,255'b0}) $fatal(1,"overflow missed");
      @(negedge clk);acc_valid=0;
      @(posedge clk);#1;
      if (!acc_ov) $fatal(1,"overflow not sticky");
      @(negedge clk);acc_clear=1;acc_valid=1;acc_pnar=1;
      @(posedge clk);#1;
      if (acc_q!==0 || acc_nar || acc_ov) $fatal(1,"clear priority");
      @(negedge clk);acc_clear=0;acc_pnar=0;acc_valid=0;
    end
    $display("PASS quire signed overflow, reserved NaR, sticky flags, clear priority");$fflush();
    fd=$fopen("vectors/multiply.txt","r");count=0;pending_result=0;pending_valid=0;
    @(negedge clk);reg_rst=1;
    @(posedge clk);#1;
    if (reg_v0 || reg_v1 || reg_r0!==0 || reg_r1!==0) $fatal(1,"registered reset");
    while (!$feof(fd)) begin
      @(negedge clk);
      rc=$fscanf(fd,"%h %h %h %h %h\n",reg_a,reg_b,ex0,ex1,ep);
      if (rc!=5) $fatal(1,"malformed registered vector");
      reg_rst=0;reg_valid=(count%7!=0);
      @(posedge clk);#1;
      if (reg_r0!==pending_result || reg_r1!==pending_result ||
          reg_v0!==pending_valid || reg_v1!==pending_valid) $fatal(1,"registered latency %0d",count);
      pending_result=ex0;pending_valid=reg_valid;count++;
    end
    @(negedge clk);reg_valid=0;
    @(posedge clk);#1;
    if (reg_r0!==pending_result || reg_r1!==pending_result || reg_v0!==pending_valid || reg_v1!==pending_valid)
      $fatal(1,"registered final flush");
    $fclose(fd);$display("PASS registered multiplier %0d transactions including invalid cycles and flush",count);$fflush();
    $display("ALL RTL TESTS PASSED");$finish;
  end
endmodule
