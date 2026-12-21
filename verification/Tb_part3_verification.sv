`timescale 1ns/1ns

module Tb_part3_verification;
    logic clk = 0, rst = 1;
    always #5 clk = ~clk;

    wire [31:0] out1, out2;
    mips_pipeline_cached dut(.clk(clk), .rst(rst), .out1(out1), .out2(out2));

    wire [31:0] pc = dut.Frontend.pc;
    wire [31:0] miss_addr = dut.Frontend.ICache.miss_addr;
    wire pending = dut.Frontend.ICache.pending;
    wire accepted = dut.Frontend.instruction_valid;
    wire hit = accepted && !pending;
    wire miss = dut.Frontend.mem_req_valid && dut.Frontend.mem_req_ready;

    int cycle, hits, misses, drops, stalls, forwards, stores;
    logic [31:0] expected_pc = 0;
    logic expected_id_valid = 0;

    // In the cold run, the loop evicts slt before the next lw.
    // For the load-use check, put just slt in line 1 before the first lw.
    initial begin
        if ($test$plusargs("warm")) begin
            wait (!rst && pc == 16);
            @(negedge clk);
            dut.Frontend.ICache.data[1] = dut.Frontend.InstMem.mem_inst[5];
            dut.Frontend.ICache.tag[1] = 28'd1;
            dut.Frontend.ICache.valid[1] = 1'b1;
            $display("WARM: slt at PC 20 in line 1");
        end
    end

    initial begin
        @(negedge clk);
        if (dut.Frontend.ICache.valid !== 4'b0) $fatal(1, "Cache not empty after reset");
        rst = 0;
        for (cycle = 1; cycle <= 400; cycle++) begin
            @(posedge clk);
            if (pc !== expected_pc) $fatal(1, "Expected PC %0d, got %0d", expected_pc, pc);
            if (dut.Frontend.id_valid !== expected_id_valid)
                $fatal(1, "Wrong IF/ID valid bit at cycle %0d", cycle);
            if (!dut.Frontend.stall)
                expected_id_valid = accepted && !dut.redirect_valid;
            if (dut.redirect_valid)
                expected_pc = dut.redirect_pc;
            else if (accepted)
                expected_pc = pc + 4;

            if (miss) begin
                misses++;
                $display("c=%0d MISS pc=%0d", cycle, pc);
            end
            if (hit) begin
                hits++;
                $display("c=%0d HIT pc=%0d inst=%h", cycle, pc, dut.Frontend.instruction);
            end
            if (accepted && pending)
                $display("c=%0d FILL pc=%0d inst=%h", cycle, pc, dut.Frontend.instruction);
            if (dut.redirect_valid && pending)
                $display("c=%0d BRANCH pc=%0d target=%0d pending=%0d", cycle,
                         dut.ex_pc_plus4 - 4, dut.redirect_pc, miss_addr);
            if (dut.Frontend.mem_resp_valid && miss_addr != pc) begin
                if (accepted !== 1'b0) $fatal(1, "Stale instruction accepted");
                drops++;
                $display("c=%0d DROP addr=%0d pc=%0d", cycle, miss_addr, pc);
            end
            if (accepted && dut.Frontend.instruction !== dut.Frontend.InstMem.mem_inst[pc >> 2])
                $fatal(1, "Wrong instruction at PC %0d", pc);

            if (dut.Frontend.stall) begin
                stalls++;
                $display("c=%0d STALL pc=%0d id_inst=%h", cycle, pc, dut.Frontend.id_instruction);
            end
            if (dut.Backend.forward_a != 0 || dut.Backend.forward_b != 0) begin
                forwards++;
                $display("c=%0d FWD a=%b b=%b rs=%0d wbdata=%0d", cycle,
                         dut.Backend.forward_a, dut.Backend.forward_b, dut.ex_rs, dut.wb_data);
            end
            if (dut.Backend.mem_valid && dut.Backend.mem_write) begin
                stores++;
                $display("c=%0d STORE addr=%0d data=%0d", cycle,
                         dut.Backend.mem_result, dut.Backend.mem_store_data);
            end

            // Let the halt branch repeat once to check a hit after the redirect.
            if (out2 === 1 && pc == 56 && hit) begin
                if (out1 !== 22 || stores != 2 || misses == 0 || drops == 0)
                    $fatal(1, "Wrong result or missing cache events");
                if ($test$plusargs("warm") && (stalls != 1 || forwards == 0))
                    $fatal(1, "Missing load-use stall or forwarding");
                $display("hits=%0d misses=%0d drops=%0d stalls=%0d forwards=%0d",
                         hits, misses, drops, stalls, forwards);
                $display("PART 3 VERIFICATION PASS out1=%0d out2=%0d", out1, out2);
                $finish;
            end
        end
        $fatal(1, "Timeout at PC %0d", pc);
    end
endmodule
