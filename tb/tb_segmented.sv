`timescale 1ns/1ps
module tb_segmented;
  logic active;
  logic [11:0] a,b;
  logic [23:0] product,expected;
  logic [3:0] enables,expected_en;
  significand_mult #(.SEGMENTED(1)) dut (.active(active),.a(a),.b(b),
    .product(product),.segment_en(enables));
  initial begin
    active=0;
    for (integer aa=0;aa<4096;aa++) begin
      for (integer bb=0;bb<4096;bb++) begin
        active=1;a=12'(aa);b=12'(bb);expected=24'(aa*bb);#1;
        expected_en={((aa>>6)!=0&&(bb>>6)!=0),((aa>>6)!=0&&(bb&63)!=0),
                     ((aa&63)!=0&&(bb>>6)!=0),((aa&63)!=0&&(bb&63)!=0)};
        if (product!==expected || enables!==expected_en)
          $fatal(1,"segment mismatch a=%h b=%h product=%h expected=%h en=%h expected_en=%h",a,b,product,expected,enables,expected_en);
      end
    end
    active=0;#1;
    if (product!==0 || enables!==0) $fatal(1,"inactive segmentation");
    $display("PASS segmented raw products 16777216 plus inactive case");$fflush();$finish;
  end
endmodule
