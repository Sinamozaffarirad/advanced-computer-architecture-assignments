`timescale 1ns/1ns

module Tb;
    reg clk;
    reg rst;
    wire [31:0] out1, out2;
    integer checks;
    integer k;

    mips uut(.clk(clk), .rst(rst), .out1(out1), .out2(out2));

    task report;
        input [8*80-1:0] label;
        input [31:0] expected;
        input [31:0] actual;
        begin
            checks = checks + 1;
            if (expected === actual)
                $display("PASS %-24s expected/golden=%08h actual=%08h",
                         label, expected, actual);
            else
                $display("FAIL %-24s expected/golden=%08h actual=%08h, time: %0t",
                         label, expected, actual, $time());
        end
    endtask

    // One instruction per pulse. The caller preloads architectural inputs.
    task step;
        input [31:0] pc_value;
        input [31:0] instruction;
        input [31:0] expected_pc;
        input [8*80-1:0] label;
        begin
            clk = 1'b0;
            uut.DP.PC.out = pc_value;
            uut.DP.InstMem.mem_inst[pc_value >> 2] = instruction;
            #2;
            clk = 1'b1;
            #2;
            clk = 1'b0;
            #2;
            report(label, expected_pc, uut.DP.PC.out);
        end
    endtask

    task regcheck;
        input [8*80-1:0] label;
        input [4:0] regno;
        input [31:0] expected;
        begin
            report(label, expected, uut.DP.RegFile.register[regno]);
        end
    endtask

    task rtype;
        input [31:0] pc_value;
        input [5:0] funct;
        input [4:0] rs, rt, rd, shamt;
        input [31:0] a, b, expected;
        input [8*80-1:0] label;
        begin
            uut.DP.RegFile.register[rs] = a;
            uut.DP.RegFile.register[rt] = b;
            step(pc_value, {6'b000000, rs, rt, rd, shamt, funct},
                 pc_value+4, label);
            regcheck(label, rd, expected);
        end
    endtask

    task itype;
        input [31:0] pc_value;
        input [5:0] op;
        input [4:0] rs, rt;
        input [15:0] imm;
        input [31:0] a, expected;
        input [8*80-1:0] label;
        begin
            uut.DP.RegFile.register[rs] = a;
            step(pc_value, {op, rs, rt, imm}, pc_value+4, label);
            regcheck(label, rt, expected);
        end
    endtask

    initial begin
        clk = 0;
        rst = 0;
        checks = 0;

        // Assert reset while clock is low: this RTL uses always @(posedge clk,rst).
        #1 rst = 1;
        #1 rst = 0;

        // Avoid reliance on $readmemb input files; explicitly initialize all state.
        for (k=0; k<256; k=k+1)
            uut.DP.InstMem.mem_inst[k] = 32'b0;

        for (k=0; k<512; k=k+1)
            uut.DP.data_mem.mem_data[k] = 32'b0;

        for (k=0; k<32; k=k+1)
            uut.DP.RegFile.register[k] = 32'b0;

        #1;

        rtype(0,  6'b100000, 1, 2, 3, 0,
              -32'sd237, 32'd918, 32'd681, "R add");
        rtype(4,  6'b100010, 1, 2, 3, 0,
              32'd143, 32'd578, -32'sd435, "R sub");
        rtype(8,  6'b100100, 1, 2, 3, 0,
              32'h9d40b6e7, 32'h728c5ad1, 32'h100012c1, "R and");
        rtype(12, 6'b100101, 1, 2, 3, 0,
              32'h341a097e, 32'hc285b0a1, 32'hf69fb9ff, "R or");
        rtype(16, 6'b100110, 1, 2, 3, 0,
              32'h7c3ef109, 32'h2618b4d2, 32'h5a2645db, "R xor");
        rtype(20, 6'b100111, 1, 2, 3, 0,
              32'h1267ac90, 32'ha9341b62, 32'h4488400d, "R nor");
        rtype(24, 6'b101010, 1, 2, 3, 0,
              -32'sd137, 32'd46, 32'd1, "R slt signed");
        rtype(28, 6'b000000, 0, 2, 3, 5,
              32'd0, 32'h0239ab67, 32'h47356ce0, "R sll");
        rtype(32, 6'b000010, 0, 2, 3, 9,
              32'd0, 32'hd4568b2d, 32'h006a2b45, "R srl");
        rtype(36, 6'b000011, 0, 2, 3, 7,
              32'd0, 32'ha5647219, 32'hff4ac8e4, "R sra");

        itype(40, 6'b001000, 1, 2, 16'hffe5,
              32'd643, 32'd616, "addi sign extend");
        itype(44, 6'b001010, 1, 2, 16'hffe9,
              32'd183, 32'd0, "slti signed");

        // (124 - 16) / 4 = word 27.
        uut.DP.data_mem.mem_data[27] = 32'h72d8a61b;
        uut.DP.RegFile.register[1] = 32'd124;
        step(48, {6'b100011, 5'd1, 5'd2, 16'hfff0}, 52, "lw negative offset");
        regcheck("lw word 27", 2, 32'h72d8a61b);

        // (140 + 28) / 4 = word 42.
        uut.DP.RegFile.register[1] = 32'd140;
        uut.DP.RegFile.register[2] = 32'hb63e570c;
        step(52, {6'b101011, 5'd1, 5'd2, 16'd28}, 56, "sw positive offset");
        report("sw word 42", 32'hb63e570c, uut.DP.data_mem.mem_data[42]);

        itype(56, 6'b001100, 1, 2, 16'h9b72,
              32'hb3425ee9, 32'h00001a60, "andi zero extend");
        itype(60, 6'b001101, 1, 2, 16'hb891,
              32'h468b0c25, 32'h468bbcb5, "ori zero extend");
        itype(64, 6'b001110, 1, 2, 16'hd67b,
              32'h63b4a29d, 32'h63b474e6, "xori zero extend");
        itype(68, 6'b001111, 0, 2, 16'h9e53,
              32'd0, 32'h9e530000, "lui");

        uut.DP.RegFile.register[1] = 32'h91d07cb6;
        uut.DP.RegFile.register[2] = 32'h91d07cb6;
        step(72, {6'b000100, 5'd1, 5'd2, 16'd9}, 112, "beq taken");

        uut.DP.RegFile.register[1] = 32'd619;
        uut.DP.RegFile.register[2] = 32'd614;
        step(84, {6'b000100, 5'd1, 5'd2, 16'd7}, 88, "beq not taken");

        uut.DP.RegFile.register[1] = -32'sd83;
        uut.DP.RegFile.register[2] = 32'd247;
        step(88, {6'b000101, 5'd1, 5'd2, 16'hfffb}, 72, "bne taken negative");

        uut.DP.RegFile.register[1] = 32'h582dc3a9;
        uut.DP.RegFile.register[2] = 32'h582dc3a9;
        step(84, {6'b000101, 5'd1, 5'd2, 16'd6}, 88, "bne not taken");

        step(92, {6'b000010, 26'd19}, 172, "j target");
        step(172, {6'b000011, 26'd17}, 244, "jal target");
        regcheck("jal link r31", 31, 176);

        uut.DP.RegFile.register[4] = 32'd332;
        step(244,
             {6'b000000, 5'd4, 5'd0, 5'd0, 5'd0, 6'b001000},
             332, "jr target");

        $display("Completed %0d comparisons. FAIL lines above indicate mismatches.",
                 checks);
        #1 $finish;
    end
endmodule
