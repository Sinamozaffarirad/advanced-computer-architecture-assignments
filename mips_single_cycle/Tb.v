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
              32'd17, 32'd25, 32'd42, "R add");
        rtype(4,  6'b100010, 1, 2, 3, 0,
              32'd50, 32'd8, 32'd42, "R sub");
        rtype(8,  6'b100100, 1, 2, 3, 0,
              32'hf0f0, 32'h0ff0, 32'h00f0, "R and");
        rtype(12, 6'b100101, 1, 2, 3, 0,
              32'hf000, 32'h00f0, 32'hf0f0, "R or");
        rtype(16, 6'b100110, 1, 2, 3, 0,
              32'hffff0000, 32'h00ff00ff, 32'hff0000ff, "R xor");
        rtype(20, 6'b100111, 1, 2, 3, 0,
              32'h0f0f0f0f, 32'h33333333,
              ~(32'h0f0f0f0f | 32'h33333333), "R nor");
        rtype(24, 6'b101010, 1, 2, 3, 0,
              32'hffffffff, 32'd1, 32'd1, "R slt signed");
        rtype(28, 6'b000000, 1, 2, 3, 4,
              32'd0, 32'h3, 32'h30, "R sll");
        rtype(32, 6'b000010, 1, 2, 3, 4,
              32'd0, 32'hf0, 32'hf, "R srl");
        rtype(36, 6'b000011, 1, 2, 3, 4,
              32'd0, 32'hfffffff0, 32'hffffffff, "R sra");

        // Controller opcodes: addi=001000, slti=001001
        itype(40, 6'b001000, 1, 2, 16'hfffe,
              32'd10, 32'd8, "addi sign extend");
              
        // Updated slti signed test case with imm = 16'h0001 (-1 < 1 -> 1)
        itype(44, 6'b001001, 1, 2, 16'h0001,
              32'hffffffff, 32'd1, "slti signed");

        // lw opcode = 001010
        uut.DP.data_mem.mem_data[5] = 32'hcafe1234;
        uut.DP.RegFile.register[1] = 32'd20;
        step(48, {6'b001010, 5'd1, 5'd2, 16'd0}, 52, "lw");
        regcheck("lw", 2, 32'hcafe1234);

        // sw opcode = 001011
        uut.DP.RegFile.register[1] = 32'd24;
        uut.DP.RegFile.register[2] = 32'h12345678;
        step(52, {6'b001011, 5'd1, 5'd2, 16'd0}, 56, "sw");
        report("sw memory[6]", 32'h12345678,
               uut.DP.data_mem.mem_data[6]);

        // andi opcode = 001110
        itype(56, 6'b001110, 1, 2, 16'h00ff,
              32'h12345678, 32'h78, "andi zero extend");

        // ori opcode = 001111
        itype(60, 6'b001111, 1, 2, 16'h00ff,
              32'h12340000, 32'h123400ff, "ori zero extend");

        // xori opcode = 010000
        itype(64, 6'b010000, 1, 2, 16'hffff,
              32'h12340000, 32'h1234ffff, "xori zero extend");

        // lui opcode = 010001
        itype(68, 6'b010001, 1, 2, 16'h1234,
              32'd0, 32'h12340000, "lui");

        // beq opcode = 001100
        uut.DP.RegFile.register[1] = 7;
        uut.DP.RegFile.register[2] = 7;
        step(72, {6'b001100, 5'd1, 5'd2, 16'd2}, 84, "beq taken");

        uut.DP.RegFile.register[1] = 7;
        uut.DP.RegFile.register[2] = 8;
        step(84, {6'b001100, 5'd1, 5'd2, 16'd2}, 88, "beq not taken");

        // bne opcode = 001101
        uut.DP.RegFile.register[1] = 7;
        uut.DP.RegFile.register[2] = 8;
        step(88, {6'b001101, 5'd1, 5'd2, 16'hfffe}, 84,
             "bne taken negative");

        uut.DP.RegFile.register[1] = 9;
        uut.DP.RegFile.register[2] = 9;
        step(84, {6'b001101, 5'd1, 5'd2, 16'd1}, 88,
             "bne not taken");

        // j opcode = 000010
        step(92, {6'b000010, 26'd40}, 160, "j target");

        // jal opcode = 000011
        step(160, {6'b000011, 26'd45}, 180, "jal target");
        regcheck("jal link r31", 31, 164);

        // jr is R-type: opcode=000000, funct=001000
        uut.DP.RegFile.register[4] = 32'd200;
        step(180,
             {6'b000000, 5'd4, 5'd0, 5'd0, 5'd0, 6'b001000},
             200, "jr target");

        $display("Completed %0d comparisons. FAIL lines above indicate mismatches.",
                 checks);
        #1 $finish;
    end
endmodule
