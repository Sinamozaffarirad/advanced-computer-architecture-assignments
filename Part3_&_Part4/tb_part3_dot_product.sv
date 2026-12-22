`timescale 1ns/1ns

module tb_part3_dot_product;
    logic clk;
    logic rst;
    wire [31:0] out1;
    wire [31:0] out2;

    // Instance of pipelined processor
    mips_pipeline uut (
        .clk(clk),
        .rst(rst),
        .out1(out1),
        .out2(out2)
    );

    // Clock generation: 10ns period (50MHz)
    always #5 clk = ~clk;

    initial begin
        clk = 0;
        rst = 1;
        #20;
        @(negedge clk);
        rst = 0;

        // Monitor completion or timeout
        // Expected out1 = 70 (0x00000046), out2 = 1 (DONE)
        fork
            begin
                wait (out2 == 32'd1);
                repeat (5) @(posedge clk); // Allow pipeline to settle

                $display("\n========================================");
                $display("           PART 3 & 4 TEST RESULT       ");
                $display("========================================");
                $display("Final out1 (Dot Product Result) : %0d (Expected: 70)", $signed(out1));
                $display("Final out2 (DONE Flag)          : %0d (Expected: 1)", out2);

                if (out1 == 32'd70 && out2 == 32'd1) begin
                    $display(">>> TEST STATUS: [ PASS ] <<<");
                end else begin
                    $display(">>> TEST STATUS: [ FAIL ] <<<");
                end
                $display("========================================\n");
                $finish;
            end
            begin
                #100000; // Timeout after 100us
                $display("\n[ERROR] Simulation timed out! Core did not set DONE=1 (out2).");
                $display("Final out1 (Dot Product Result) : %0d (Expected: 70)", $signed(out1));
                $display("Final out2 (DONE Flag)          : %0d (Expected: 1)", out2);
                $display(">>> TEST STATUS: [ FAIL ] <<<");
                $finish;
            end
        join
    end
endmodule
