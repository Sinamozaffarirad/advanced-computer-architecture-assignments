`timescale 1ns/1ns
module tb;
  reg clk=0, rst=1;
  wire [31:0] out1, out2;
  mips_pipeline dut(.clk(clk),.rst(rst),.out1(out1),.out2(out2));
  always #5 clk=~clk;
  integer i, nstall=0, nredir=0, nfwd=0;
  initial begin
    #12 rst=0;
    for(i=0;i<400;i=i+1) begin
      @(posedge clk); #1;
      if(dut.Frontend.stall) begin nstall=nstall+1; $display("t=%0t STALL  id_inst=%h", $time, dut.Frontend.id_instruction); end
      if(dut.redirect_valid) begin nredir=nredir+1; $display("t=%0t REDIRECT -> pc=%0d", $time, dut.redirect_pc); end
      if(dut.Backend.Forward.forward_a!=0||dut.Backend.Forward.forward_b!=0) begin
        nfwd=nfwd+1;
        $display("t=%0t FWD a=%b b=%b rs=%0d rt=%0d memres=%0d wbdata=%0d", $time,
          dut.Backend.Forward.forward_a, dut.Backend.Forward.forward_b, dut.ex_rs, dut.ex_rt,
          dut.Backend.mem_result, dut.wb_data);
      end
      if(dut.Backend.mem_valid && dut.Backend.mem_write)
        $display("t=%0t STORE addr=%0d data=%0d", $time, dut.Backend.mem_result, dut.Backend.mem_store_data);
    end
    $display("stalls=%0d redirects=%0d forwards=%0d", nstall, nredir, nfwd);
    $display("out1=%0d out2=%0d", out1, out2);
    $finish;
  end
endmodule
