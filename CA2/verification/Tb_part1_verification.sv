`timescale 1ns/1ns

// ---------------------------------------------------------------------------
// CA2 - Part 1 verification testbench (forwarding + hazard detection)
//
// Self-contained: every test builds its own program in the instruction memory
// array and its own data image, exactly like the original
// Tb_pipeline_verification.sv. No external .txt files are needed beyond the
// zero-filled placeholders that verify_pipeline.ps1 creates.
//
// Checks performed:
//   T1  ALU RAW, distance 1  (EX/MEM -> EX forwarding)
//   T2  ALU RAW, distance 2  (MEM/WB -> EX forwarding)
//   T3  load-use RAW, distance 1 (stall + MEM/WB forwarding)
//   T4  load-use RAW, distance 2 (no stall, MEM/WB forwarding)
//   T5  store data forwarding (sw right after addi)
//   T6  store base forwarding (sw right after addi of base)
//   T7  branch taken: two wrong-path instructions flushed
//   T8  branch not taken: no flush, fall-through executes
//   T9  jump / jal / jr: link register and flush
//   T10 $0 is never forwarded and never written
// ---------------------------------------------------------------------------

module Tb_part1_verification;
    localparam int MaxCycles = 400;
    localparam int ResultWord = 500, DoneWord = 501;

    // Opcode map of this project (shared/cntrlr.v)
    localparam logic [5:0] ADDI = 6'h08, SLTI = 6'h0a, LW = 6'h23, SW = 6'h2b,
                           BEQ  = 6'h04, BNE  = 6'h05, ORI = 6'h0d, J = 6'h02,
                           JAL  = 6'h03;
    localparam logic [5:0] ADD = 6'h20, SUB = 6'h22, SLT = 6'h2a, JR = 6'h08;

    logic clk = 0;
    logic rst = 1;
    always #5 clk = ~clk;

    wire [31:0] out1, out2;
    mips_pipeline dut(.clk(clk), .rst(rst), .out1(out1), .out2(out2));

    logic [31:0] program_words [0:255];
    logic [31:0] initial_mem   [0:511];

    int cursor, halt_word, cycle;
    string test_name;
    int stalls_seen, redirects_seen, forwards_seen;

    // ---------------------------------------------------------------- helpers
    task automatic check(input string what, input logic [31:0] actual,
                         input logic [31:0] expected);
        if (actual !== expected)
            $fatal(1, "FAIL [%s, cycle %0d] %s: expected 0x%08h, got 0x%08h",
                   test_name, cycle, what, expected, actual);
    endtask

    task automatic prepare;
        cursor = 1;                       // word 0 stays a NOP (reset release)
        foreach (program_words[i]) program_words[i] = 32'b0;
        foreach (initial_mem[i])   initial_mem[i]   = 32'b0;
    endtask

    task automatic emit(input logic [31:0] instruction);
        if (cursor >= 256) $fatal(1, "Test program exceeds instruction memory");
        program_words[cursor] = instruction;
        cursor++;
    endtask

    task automatic at_word(input int address);
        if (address < cursor) $fatal(1, "Test program labels overlap at word %0d", address);
        cursor = address;
    endtask

    task automatic r(input logic [5:0] fn, input logic [4:0] rd, rs, rt,
                     input logic [4:0] shamt = 0);
        emit({6'b0, rs, rt, rd, shamt, fn});
    endtask

    task automatic i(input logic [5:0] op, input logic [4:0] rt, rs, input int imm);
        emit({op, rs, rt, imm[15:0]});
    endtask

    task automatic branch(input logic [5:0] op, input logic [4:0] rs, rt,
                          input int target_word);
        i(op, rt, rs, target_word - cursor - 1);
    endtask

    task automatic jump(input logic [5:0] op, input int target_word);
        int offset;
        offset = target_word - cursor - 1;
        emit({op, offset[25:0]});
    endtask

    // Store the result register to address 2000 and set the done flag at 2004.
    task automatic finish_program(input logic [4:0] result_reg);
        i(ADDI, 30, 0, 2000);
        i(SW, result_reg, 30, 0);
        i(ADDI, 31, 0, 1);
        i(SW, 31, 30, 4);
        halt_word = cursor;
        jump(J, halt_word);
    endtask

    // ------------------------------------------------------------- run engine
    task automatic run_program(input string name);
        int guard;

        test_name = name;
        rst = 1;
        cycle = 0;
        stalls_seen = 0;
        redirects_seen = 0;
        forwards_seen = 0;

        @(negedge clk);   // let the DUT finish its startup $readmem calls
        foreach (program_words[k]) dut.Frontend.InstMem.mem_inst[k] = program_words[k];
        foreach (initial_mem[k])   dut.Backend.mem_data[k]           = initial_mem[k];

        @(posedge clk); #1;
        check("reset PC", dut.Frontend.pc, 32'b0);
        check("reset valid bits", {dut.Frontend.id_valid, dut.ex_valid,
                                   dut.Backend.mem_valid, dut.Backend.wb_valid}, 4'b0);
        check("reset redirect/write gates", {dut.redirect_valid, dut.wb_write}, 2'b0);

        @(negedge clk);
        rst = 0;

        guard = 0;
        while (out2 !== 32'd1 && guard < MaxCycles) begin
            @(posedge clk);
            cycle++;
            guard++;
            // Counters for the report (sampled just after the edge).
            #1;
            if (dut.Frontend.stall) stalls_seen++;
            if (dut.redirect_valid) redirects_seen++;
            if (dut.Backend.Forward.forward_a != 2'b00 ||
                dut.Backend.Forward.forward_b != 2'b00) forwards_seen++;
        end

        if (out2 !== 32'd1)
            $fatal(1, "FAIL [%s] timeout after %0d cycles (out1=%0d, out2=%0d)",
                   test_name, cycle, out1, out2);

        // Let the terminal jump loop settle, then check the architectural state.
        repeat (4) @(posedge clk);

        $display("PASS %-28s out1=%0d  out2=%0d  (%0d cycles, %0d stalls, %0d redirects, %0d forwards)",
                 test_name, out1, out2, cycle, stalls_seen, redirects_seen, forwards_seen);
    endtask

    // ------------------------------------------------------------------ tests
    // T1: ALU result used by the very next instruction -> EX/MEM forwarding.
    task automatic t1_alu_raw_distance1;
        prepare();
        i(ADDI, 1, 0, 10);
        i(ADDI, 2, 1, 5);      // needs r1 from EX/MEM
        r(ADD,  3, 2, 1);      // needs r2 from EX/MEM and r1 from MEM/WB
        finish_program(3);
        run_program("T1 ALU RAW distance 1");
        check("T1 result", out1, 32'd25);
        if (forwards_seen == 0) $fatal(1, "FAIL [T1] no forwarding event observed");
    endtask

    // T2: producer two instructions ahead -> MEM/WB forwarding.
    task automatic t2_alu_raw_distance2;
        prepare();
        i(ADDI, 1, 0, 100);
        i(ADDI, 9, 0, 1);      // independent filler
        r(ADD,  2, 1, 1);      // r1 comes from MEM/WB
        finish_program(2);
        run_program("T2 ALU RAW distance 2");
        check("T2 result", out1, 32'd200);
        if (forwards_seen == 0) $fatal(1, "FAIL [T2] no forwarding event observed");
    endtask

    // T3: load immediately followed by its consumer -> one stall + forwarding.
    task automatic t3_load_use_distance1;
        prepare();
        initial_mem[0] = 32'd41;
        i(LW,   1, 0, 0);      // r1 <- mem[0]
        i(ADDI, 2, 1, 1);      // load-use hazard: must stall one cycle
        finish_program(2);
        run_program("T3 load-use distance 1");
        check("T3 result", out1, 32'd42);
        if (stalls_seen != 1)
            $fatal(1, "FAIL [T3] expected exactly 1 load-use stall, saw %0d", stalls_seen);
    endtask

    // T4: load, one independent instruction, then the consumer -> no stall.
    task automatic t4_load_use_distance2;
        prepare();
        initial_mem[0] = 32'd7;
        i(LW,   1, 0, 0);
        i(ADDI, 9, 0, 1);      // independent filler
        r(ADD,  2, 1, 9);      // r1 forwarded from MEM/WB
        finish_program(2);
        run_program("T4 load-use distance 2");
        check("T4 result", out1, 32'd8);
        if (stalls_seen != 0)
            $fatal(1, "FAIL [T4] unexpected stall (%0d) with a one-instruction gap", stalls_seen);
    endtask

    // T5: store data forwarded from the previous ALU instruction.
    task automatic t5_store_data_forwarding;
        prepare();
        i(ADDI, 30, 0, 2000);
        i(ADDI, 1, 0, 123);
        i(SW,   1, 30, 0);     // store data r1 from EX/MEM
        i(ADDI, 31, 0, 1);
        i(SW,   31, 30, 4);
        halt_word = cursor;
        jump(J, halt_word);
        run_program("T5 store data forwarding");
        check("T5 stored word", out1, 32'd123);
    endtask

    // T6: store base address forwarded from the previous ALU instruction.
    task automatic t6_store_base_forwarding;
        prepare();
        i(ADDI, 1, 0, 77);
        i(ADDI, 30, 0, 2000);
        i(SW,   1, 30, 0);     // base r30 from EX/MEM, data r1 from MEM/WB
        i(ADDI, 31, 0, 1);
        i(SW,   31, 30, 4);
        halt_word = cursor;
        jump(J, halt_word);
        run_program("T6 store base forwarding");
        check("T6 stored word", out1, 32'd77);
    endtask

    // T7: taken branch, both wrong-path instructions must be flushed.
    task automatic t7_branch_taken_flush;
        prepare();
        i(ADDI, 1, 0, 1);
        i(ADDI, 2, 0, 1);
        i(ADDI, 3, 0, 55);
        branch(BEQ, 1, 2, 8);   // taken -> word 8
        i(ADDI, 3, 0, 999);     // wrong path (ID)
        i(SW,   3, 0, 2000);    // wrong path (IF) - must not write memory
        at_word(8);
        finish_program(3);
        run_program("T7 branch taken flush");
        check("T7 result", out1, 32'd55);
        if (redirects_seen == 0) $fatal(1, "FAIL [T7] no redirect observed");
    endtask

    // T8: not-taken branch, fall-through must execute normally.
    task automatic t8_branch_not_taken;
        prepare();
        i(ADDI, 1, 0, 1);
        i(ADDI, 2, 0, 2);
        branch(BEQ, 1, 2, 10);  // not taken
        i(ADDI, 3, 0, 88);      // must execute
        finish_program(3);
        at_word(10);
        i(ADDI, 3, 0, 999);     // must not execute
        jump(J, halt_word);
        run_program("T8 branch not taken");
        check("T8 result", out1, 32'd88);
    endtask

    // T9: jal writes PC+4 to r31, jr jumps back through the forwarded link.
    task automatic t9_jal_jr;
        localparam int Sub = 12;
        prepare();
        i(ADDI, 1, 0, 100);
        jump(JAL, Sub);         // r31 <- PC+4
        i(ADDI, 2, 1, 1);       // return point: r2 = 101
        finish_program(2);
        at_word(Sub);
        i(ADDI, 3, 0, 200);
        r(JR, 0, 31, 0);        // jump back to r31
        i(ADDI, 2, 0, 999);     // wrong path after jr
        run_program("T9 jal / jr");
        check("T9 result", out1, 32'd101);
        if (redirects_seen < 2) $fatal(1, "FAIL [T9] expected at least 2 redirects");
    endtask

    // T10: $0 must never be forwarded and never written.
    task automatic t10_zero_register;
        prepare();
        initial_mem[0] = 32'd1234;
        i(ADDI, 1, 0, 5);
        r(ADD,  0, 1, 1);       // write to $0 must be discarded
        r(ADD,  2, 0, 1);       // $0 must read as 0, r1 forwarded
        i(LW,   0, 0, 0);       // load into $0 must be discarded
        r(ADD,  3, 0, 2);       // $0 still 0
        r(ADD,  4, 3, 2);       // 5 + 5 = 10
        finish_program(4);
        run_program("T10 zero register");
        check("T10 result", out1, 32'd10);
    endtask

    initial begin
        t1_alu_raw_distance1();
        t2_alu_raw_distance2();
        t3_load_use_distance1();
        t4_load_use_distance2();
        t5_store_data_forwarding();
        t6_store_base_forwarding();
        t7_branch_taken_flush();
        t8_branch_not_taken();
        t9_jal_jr();
        t10_zero_register();
        $display("PART 1 VERIFICATION PASS");
        $finish;
    end
endmodule
