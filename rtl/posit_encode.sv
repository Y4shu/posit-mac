`timescale 1ns/1ps
// Input magnitude is an unsigned integer on the 2^-112 grid.
// NUMERIC_RNE=1: arithmetic nearest/even including zero (project default).
// NUMERIC_RNE=0: Posit Standard 2022 appended-bit rounding and minpos clamp.
module posit_encode #(parameter bit NUMERIC_RNE=1'b1) (
  input logic sign,is_nar,
  input logic [255:0] magnitude,
  output logic [15:0] bits
);
  logic [319:0] stream;
  logic [14:0] floor_code,rounded_stream,selected;
  logic guard_bit,sticky_bit;
  logic [256:0] twice_value,midpoint_sum;
  logic [255:0] lower_value,upper_value;
  integer lead,scale,k,e,run,i,f_index;

  function automatic [255:0] candidate_value(input logic [14:0] code);
    integer c,r,cursor,kk,ee,ff,mm,j,sh;
    logic rb,counting;
    logic [255:0] wide;
    begin
      c=int'({1'b0,code});r=0;rb=code[14];counting=1;
      for (j=14;j>=0;j=j-1) begin
        if (counting && code[j]==rb) r=r+1;
        else counting=0;
      end
      kk=rb?r-1:-r;
      cursor=14-r;
      if (cursor>=0) cursor=cursor-1;
      ee=0;
      for (j=0;j<2;j=j+1) begin
        ee=ee<<1;
        if (cursor>=0) begin ee=ee|((c>>cursor)&1);cursor=cursor-1;end
      end
      ff=cursor+1;
      mm=(1<<ff)|(c&((1<<ff)-1));
      sh=4*kk+ee-ff+112;
      wide=256'(mm);
      candidate_value=(code==0)?256'b0:(wide<<sh);
    end
  endfunction

  round_rne rounding (.retained(floor_code),.guard_bit(guard_bit),
    .sticky_bit(sticky_bit),.rounded(rounded_stream));

  always_comb begin
    lead=-1;
    for (i=0;i<256;i=i+1) if (magnitude[i]) lead=i;
    scale=lead-112;
    k=scale>>>2;
    e=scale-4*k;
    run=(k>=0)?k+1:-k;
    stream=0;f_index=0;
    for (i=0;i<320;i=i+1) begin
      if (i<run) stream[319-i]=(k>=0);
      else if (i==run) stream[319-i]=(k<0);
      else if (i==run+1) stream[319-i]=((e>>1)&1)!=0;
      else if (i==run+2) stream[319-i]=(e&1)!=0;
      else begin
        f_index=lead-1-(i-run-3);
        if (f_index>=0 && f_index<256) stream[319-i]=magnitude[f_index];
      end
    end
    floor_code=stream[319:305];
    guard_bit=stream[304];
    sticky_bit=|stream[303:0];
  end

  always_comb begin
    lower_value=0;upper_value=0;twice_value=0;midpoint_sum=0;
    selected=rounded_stream;
    if (NUMERIC_RNE) begin
      lower_value=candidate_value(floor_code);
      upper_value=candidate_value(floor_code==15'h7fff ? floor_code : floor_code+15'd1);
      twice_value={magnitude,1'b0};
      midpoint_sum={1'b0,lower_value}+{1'b0,upper_value};
      selected=floor_code;
      if (floor_code!=15'h7fff && (twice_value>midpoint_sum ||
          (twice_value==midpoint_sum && floor_code[0]))) selected=floor_code+15'd1;
    end else if (magnitude!=0 && selected==0) selected=15'd1;
    if (magnitude==0) selected=0;
    bits=sign?(~{1'b0,selected}+16'd1):{1'b0,selected};
    if (is_nar) bits=16'h8000;
  end
endmodule
