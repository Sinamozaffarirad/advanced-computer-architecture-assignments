`timescale 1ns/1ns

module Tb_pipeline_verification;
    localparam int MaxCycles = 512, MaxEffects = 128;
    localparam int ResultWord = 500, DoneWord = 501;
    localparam logic [31:0] StaleSum = 32'd2, FreshSum = 32'd14;

    // Waterloo opcodes and the MIPS32 LUI opcode, independent of the RTL decoder.
    localparam logic [5:0] ADDI = 6'h08, SLTI = 6'h0a, LW = 6'h23, SW = 6'h2b,
                           BEQ = 6'h04, BNE = 6'h05, ANDI = 6'h0c, ORI = 6'h0d,
                           XORI = 6'h0e, LUI = 6'h0f, J = 6'h02, JAL = 6'h03;
    localparam logic [5:0] ADD = 6'h20, SUB = 6'h22, AND_FN = 6'h24, OR_FN = 6'h25,
                           XOR_FN = 6'h26, NOR_FN = 6'h27, SLT = 6'h2a,
                           SLL = 6'h00, SRL = 6'h02, SRA = 6'h03, JR = 6'h08;

    logic clk = 0;
    logic rst = 1;
    always #5 clk = ~clk;

    wire [31:0] single_result, single_done, pipe_result, pipe_done;
    mips single_cycle(clk, rst, single_result, single_done);
    mips_pipeline pipe(clk, rst, pipe_result, pipe_done);

    logic [31:0] program_words [0:255];
    logic [31:0] initial_mem [0:511];
    logic [31:0] expected_mem [0:511];
    logic [31:0] expected_regs [0:31];
    logic [36:0] single_regs [0:MaxEffects-1], pipe_regs [0:MaxEffects-1];
    logic [63:0] single_stores [0:MaxEffects-1], pipe_stores [0:MaxEffects-1];

    int cursor, halt_word, expected_stores;
    int single_reg_count, pipe_reg_count, single_store_count, pipe_store_count;
    int cycle, checked_cycles, redirects, concurrent_accesses;
    string test_name;

    task automatic check(input string description, input logic [191:0] actual, expected);
        if (actual !== expected)
            $fatal(1, "FAIL [%s, cycle %0d] %s: expected 0x%0h, got 0x%0h",
                   test_name, cycle, description, expected, actual);
    endtask

    task automatic prepare;
        // The legacy PC and register file also react when reset is deasserted.
        // Start with a NOP so reset release cannot cause a side effect before tracing.
        cursor = 1;
        expected_stores = 0;
        foreach (program_words[i]) program_words[i] = 32'b0;
        foreach (expected_regs[i]) expected_regs[i] = 32'b0;
        foreach (initial_mem[i]) initial_mem[i] = 32'h6b3187e5 ^ (32'h00013b59 * i);
        initial_mem[ResultWord] = 0;
        initial_mem[DoneWord] = 0;
        expected_mem = initial_mem;
    endtask

    task automatic seed(input int index, input logic [31:0] value);
        initial_mem[index] = value;
        expected_mem[index] = value;
    endtask

    task automatic expect_store(input int index, input logic [31:0] value);
        expected_mem[index] = value;
        expected_stores++;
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

    task automatic nops(input int count);
        repeat (count) emit(32'b0);
    endtask

    task automatic finish_program(input logic [4:0] done_reg);
        i(SW, done_reg, 0, 4 * DoneWord);
        expect_store(DoneWord, 1);
        halt_word = cursor;
        jump(J, halt_word);
    endtask

    task automatic arithmetic_program;
        prepare();
        seed(1, 32'h7fffffff);
        seed(2, 32'h80000000);
        seed(3, 32'hffffffff);
        seed(4, 32'h35c6a918);
        seed(5, 32'h9a73d205);

        for (int reg_num = 1; reg_num <= 5; reg_num++) begin
            i(LW, reg_num[4:0], 0, reg_num * 4);
            expected_regs[reg_num] = initial_mem[reg_num];
        end
        i(ADDI, 6, 0, 1);       expected_regs[6] = 1;
        i(ADDI, 7, 0, -32768);  expected_regs[7] = 32'hffff8000;
        i(ADDI, 8, 0, 32767);   expected_regs[8] = 32'h00007fff;
        i(ORI, 25, 0, 'hffff);  expected_regs[25] = 32'h0000ffff;
        r(ADD, 9, 1, 6);        expected_regs[9] = 32'h80000000;
        r(SUB, 10, 2, 6);       expected_regs[10] = 32'h7fffffff;
        r(AND_FN, 11, 4, 5);    expected_regs[11] = 32'h10428000;
        r(OR_FN, 12, 4, 5);     expected_regs[12] = 32'hbff7fb1d;
        r(XOR_FN, 13, 4, 5);    expected_regs[13] = 32'hafb57b1d;
        r(NOR_FN, 14, 4, 5);    expected_regs[14] = 32'h400804e2;
        r(SLT, 15, 2, 1);       expected_regs[15] = 1;
        r(SLT, 16, 1, 2);
        r(SLT, 17, 3, 3);
        r(SLL, 18, 0, 4, 0);    expected_regs[18] = 32'h35c6a918;
        r(SLL, 19, 0, 6, 31);   expected_regs[19] = 32'h80000000;
        r(SRL, 20, 0, 2, 31);   expected_regs[20] = 1;
        r(SRA, 21, 0, 2, 31);   expected_regs[21] = 32'hffffffff;
        r(SRA, 22, 0, 1, 31);
        r(SRA, 23, 0, 2, 0);    expected_regs[23] = 32'h80000000;
        i(ANDI, 24, 3, 'h8001); expected_regs[24] = 32'h00008001;
        i(XORI, 26, 3, 'hffff); expected_regs[26] = 32'hffff0000;
        i(LUI, 27, 0, 'h8001);  expected_regs[27] = 32'h80010000;
        i(SLTI, 28, 7, -32767); expected_regs[28] = 1;
        i(SLTI, 29, 8, -32768);
        i(ADDI, 30, 3, 1);
        i(LUI, 31, 0, 'hffff);  expected_regs[31] = 32'hffff0000;
        i(ADDI, 0, 0, 77);
        i(LW, 0, 0, 0);        // Word zero is nonzero. The load must leave r0 unchanged.
        i(SW, 26, 0, 4 * ResultWord);
        expect_store(ResultWord, 32'hffff0000);
        finish_program(6);
    endtask

    task automatic memory_program;
        prepare();
        seed(9, 32'h8e45c29b);
        i(ADDI, 1, 0, 2044); expected_regs[1] = 2044;
        i(LUI, 2, 0, 'hd9b7); expected_regs[2] = 32'hd9b70000;
        i(ADDI, 3, 0, 1); expected_regs[3] = 1;
        i(ADDI, 4, 0, 2000); expected_regs[4] = 2000;
        i(ADDI, 5, 0, 32); expected_regs[5] = 32;
        i(SW, 2, 1, 0); expect_store(511, 32'hd9b70000);
        i(LW, 6, 1, 0); expected_regs[6] = 32'hd9b70000;
        i(SW, 3, 1, -4); expect_store(510, 1);
        i(LW, 7, 1, -4); expected_regs[7] = 1;
        i(SW, 2, 0, 0); expect_store(0, 32'hd9b70000);
        i(LW, 8, 5, 4); expected_regs[8] = 32'h8e45c29b;
        // Three useful instructions between the load into r8 and its use as store data.
        i(LW, 9, 0, 0); expected_regs[9] = 32'hd9b70000;
        i(SW, 0, 0, 4); expect_store(1, 0);
        i(ADDI, 10, 0, -123); expected_regs[10] = 32'hffffff85;
        i(SW, 8, 5, -4); expect_store(7, 32'h8e45c29b);
        i(LW, 11, 5, -4); expected_regs[11] = 32'h8e45c29b;
        i(LW, 12, 5, -4); expected_regs[12] = 32'h8e45c29b;
        i(SW, 6, 4, 0); expect_store(ResultWord, 32'hd9b70000);
        i(ADDI, 13, 0, 77);
        i(ADDI, 13, 0, -94);
        nops(3);
        r(ADD, 14, 13, 0); expected_regs[14] = 32'hffffffa2;
        i(ADDI, 13, 0, 19); expected_regs[13] = 19;
        finish_program(3);
    endtask

    task automatic control_program;
        localparam int BeqTarget = 13, LoopBody = 16, CallCont = 22,
                       Subroutine = 34, Done = 41, Unexpected = 61;
        prepare();
        i(ADDI, 1, 0, 1);   expected_regs[1] = 1;
        i(ADDI, 2, 0, 2);   expected_regs[2] = 2;
        i(ADDI, 3, 0, 2);
        i(ADDI, 4, 0, 1);   expected_regs[4] = 1;
        i(ADDI, 10, 0, -47); expected_regs[10] = 32'hffffffd1;
        branch(BEQ, 1, 2, Unexpected);
        branch(BNE, 1, 1, Unexpected);
        i(ADDI, 11, 0, 53); expected_regs[11] = 53;
        i(ADDI, 12, 0, 69); expected_regs[12] = 69;

        branch(BEQ, 1, 1, BeqTarget);
        i(SW, 1, 0, 40);     // Wrong path in ID.
        i(ADDI, 20, 0, 99);  // Wrong path in IF.

        at_word(BeqTarget);
        branch(BNE, 1, 2, LoopBody);
        i(ADDI, 21, 0, 77);  // Wrong path in ID.
        i(SW, 1, 0, 44);     // Wrong path in IF.

        at_word(LoopBody);
        i(ADDI, 3, 3, -1);
        nops(3);
        branch(BNE, 3, 0, LoopBody);
        branch(BEQ, 3, 0, CallCont);  // Offset zero. The next word must execute once.

        at_word(CallCont);
        i(ADDI, 13, 0, 56); expected_regs[13] = 56;
        jump(JAL, Subroutine); expected_regs[31] = 96;
        i(SW, 14, 0, 4 * ResultWord); expect_store(ResultWord, 315);
        jump(J, Done);
        i(SW, 1, 0, 48);
        i(ADDI, 22, 0, 78);

        at_word(Subroutine);
        i(ADDI, 14, 0, 315); expected_regs[14] = 315;
        nops(3);
        r(JR, 0, 31, 0);
        i(ADDI, 23, 0, 79);
        i(SW, 1, 0, 52);

        at_word(Done);
        finish_program(4);
        at_word(Unexpected);
        jump(J, Unexpected);
    endtask

    task automatic dependency_program(input bit load_producer, input int gap);
        prepare();
        seed(0, 7);
        i(ADDI, 1, 0, 1);  // Commit a nonzero old value before replacing r1.
        i(ADDI, 3, 0, 1);
        expected_regs[3] = 1;
        nops(2);
        if (load_producer) i(LW, 1, 0, 0);
        else i(ADDI, 1, 0, 7);
        nops(gap);
        r(ADD, 2, 1, 1);  // Observe stale or fresh values on both ALU inputs.
        expected_regs[1] = 7;
        expected_regs[2] = FreshSum;
        finish_program(3);
    endtask

    task automatic record_effects;
        if (single_cycle.Regwrite && single_cycle.DP.write_reg != 0) begin
            if (single_reg_count == MaxEffects) $fatal(1, "Single-cycle register trace overflow");
            single_regs[single_reg_count] = {single_cycle.DP.write_reg, single_cycle.DP.write_data_reg};
            single_reg_count++;
        end
        if (pipe.wb_write && pipe.wb_dest != 0) begin
            if (pipe_reg_count == MaxEffects) $fatal(1, "Pipeline register trace overflow");
            pipe_regs[pipe_reg_count] = {pipe.wb_dest, pipe.wb_data};
            pipe_reg_count++;
        end
        if (single_cycle.MemWrite) begin
            if (single_store_count == MaxEffects) $fatal(1, "Single-cycle store trace overflow");
            single_stores[single_store_count] = {single_cycle.DP.alu_result,
                                                single_cycle.DP.read_data2_reg};
            single_store_count++;
        end
        if (pipe.Backend.mem_valid && pipe.Backend.mem_write) begin
            if (pipe_store_count == MaxEffects) $fatal(1, "Pipeline store trace overflow");
            pipe_stores[pipe_store_count] = {pipe.Backend.mem_result, pipe.Backend.mem_store_data};
            pipe_store_count++;
        end
    endtask

    task automatic check_pipeline_edge;
        logic redirect, id_valid, ex_valid, mem_valid;
        logic [31:0] pc, next_pc, fetched, id_instruction, id_pc_plus4;
        logic [31:0] rs_value, rt_value, immediate, load_data;
        logic [16:0] id_controls;
        logic [105:0] ex_payload;
        logic [103:0] mem_payload;

        // Sample before the edge commits writes, then check the new stage registers.
        redirect = pipe.redirect_valid;
        pc = pipe.Frontend.pc;
        if ($isunknown({redirect, pc}) || pc[1:0] != 0 || pc >= 1024)
            $fatal(1, "FAIL [%s, cycle %0d] invalid fetch PC %h or redirect %b", test_name, cycle, pc, redirect);
        next_pc = redirect ? pipe.redirect_pc : pc + 4;
        fetched = program_words[pc >> 2];
        id_valid = pipe.Frontend.id_valid;
        id_instruction = pipe.Frontend.id_instruction;
        id_pc_plus4 = pipe.Frontend.id_pc_plus4;
        rs_value = pipe.Frontend.RegFile.register[id_instruction[25:21]];
        rt_value = pipe.Frontend.RegFile.register[id_instruction[20:16]];
        immediate = pipe.Frontend.id_immediate;
        id_controls = {pipe.Frontend.id_reg_dst, pipe.Frontend.id_alu_op,
                       pipe.Frontend.id_alu_src, pipe.Frontend.id_a_src,
                       pipe.Frontend.id_jump, pipe.Frontend.id_branch,
                       pipe.Frontend.id_branch_not_equal, pipe.Frontend.id_mem_read,
                       pipe.Frontend.id_mem_write, pipe.Frontend.id_reg_write,
                       (pipe.Frontend.id_link ? 2'b10 : {1'b0, pipe.Frontend.id_mem_to_reg})};

        ex_valid = pipe.ex_valid;
        ex_payload = {pipe.Backend.ex_result, pipe.ex_rt_value, pipe.ex_pc_plus4,
                      pipe.Backend.ex_dest, pipe.ex_mem_read, pipe.ex_mem_write,
                      pipe.ex_reg_write, pipe.ex_result_src};
        mem_valid = pipe.Backend.mem_valid;
        load_data = mem_valid && pipe.Backend.mem_read
                    ? pipe.Backend.mem_data[pipe.Backend.mem_result >> 2] : 32'b0;
        mem_payload = {pipe.Backend.mem_result, load_data, pipe.Backend.mem_pc_plus4,
                       pipe.Backend.mem_dest, pipe.Backend.mem_result_src, pipe.Backend.mem_reg_write};

        if (redirect && pipe.ex_pc_plus4 != 4 * (halt_word + 1)) redirects++;
        if (!redirect && mem_valid && (pipe.Backend.mem_read || pipe.Backend.mem_write))
            concurrent_accesses++;

        #1;
        checked_cycles++;
        check("next PC", pipe.Frontend.pc, next_pc);
        check("IF/ID valid", pipe.Frontend.id_valid, !redirect);
        check("ID/EX valid", pipe.ex_valid, id_valid && !redirect);
        check("EX/MEM valid", pipe.Backend.mem_valid, ex_valid);
        check("MEM/WB valid", pipe.Backend.wb_valid, mem_valid);
        if (!redirect) begin
            check("IF/ID instruction", pipe.Frontend.id_instruction, fetched);
            check("IF/ID PC+4", pipe.Frontend.id_pc_plus4, pc + 4);
        end
        if (id_valid && !redirect) begin
            check("ID/EX operands", {pipe.ex_rs_value, pipe.ex_rt_value, pipe.ex_immediate},
                  {rs_value, rt_value, immediate});
            check("ID/EX instruction fields",
                  {pipe.ex_pc_plus4, pipe.ex_jump_offset, pipe.ex_rt, pipe.ex_rd, pipe.ex_shamt},
                  {id_pc_plus4, id_instruction[25:0], id_instruction[20:16],
                   id_instruction[15:11], id_instruction[10:6]});
            check("ID/EX controls",
                  {pipe.ex_reg_dst, pipe.ex_alu_op, pipe.ex_alu_src, pipe.ex_a_src,
                   pipe.ex_jump, pipe.ex_branch, pipe.ex_branch_not_equal, pipe.ex_mem_read,
                   pipe.ex_mem_write, pipe.ex_reg_write, pipe.ex_result_src}, id_controls);
        end
        if (ex_valid)
            check("EX/MEM payload",
                  {pipe.Backend.mem_result, pipe.Backend.mem_store_data, pipe.Backend.mem_pc_plus4,
                   pipe.Backend.mem_dest, pipe.Backend.mem_read, pipe.Backend.mem_write,
                   pipe.Backend.mem_reg_write, pipe.Backend.mem_result_src}, ex_payload);
        if (mem_valid)
            check("MEM/WB payload",
                  {pipe.Backend.wb_result, pipe.Backend.wb_load_data, pipe.Backend.wb_pc_plus4,
                   pipe.wb_dest, pipe.Backend.wb_result_src, pipe.Backend.wb_reg_write}, mem_payload);
        check("WB write enable", pipe.wb_write, mem_valid && mem_payload[0]);
        if (pipe.wb_write) begin
            case (pipe.Backend.wb_result_src)
                2'b00: check("WB ALU result", pipe.wb_data, pipe.Backend.wb_result);
                2'b01: check("WB loaded word", pipe.wb_data, pipe.Backend.wb_load_data);
                2'b10: check("WB link PC+4", pipe.wb_data, pipe.Backend.wb_pc_plus4);
                default: $fatal(1, "FAIL [%s] invalid WB result selector", test_name);
            endcase
        end
    endtask

    task automatic check_architecture(input bit short_gap);
        logic [31:0] expected_pipe_reg;
        logic [36:0] expected_write;

        foreach (expected_regs[k]) begin
            expected_pipe_reg = short_gap && k == 2 ? StaleSum : expected_regs[k];
            check($sformatf("single-cycle r%0d", k), single_cycle.DP.RegFile.register[k], expected_regs[k]);
            check($sformatf("pipeline r%0d", k), pipe.Frontend.RegFile.register[k], expected_pipe_reg);
        end
        foreach (expected_mem[k]) begin
            check($sformatf("single-cycle data word %0d", k), single_cycle.DP.data_mem.mem_data[k], expected_mem[k]);
            check($sformatf("pipeline data word %0d", k), pipe.Backend.mem_data[k], expected_mem[k]);
        end

        check("register trace length", pipe_reg_count, single_reg_count);
        for (int k = 0; k < single_reg_count; k++) begin
            expected_write = single_regs[k];
            if (short_gap && expected_write[36:32] == 5'd2) expected_write[31:0] = StaleSum;
            check($sformatf("register write %0d (destination, value)", k), pipe_regs[k], expected_write);
        end
        check("single-cycle store count", single_store_count, expected_stores);
        check("pipeline store count", pipe_store_count, expected_stores);
        for (int k = 0; k < single_store_count; k++)
            check($sformatf("store %0d (byte address, value)", k), pipe_stores[k], single_stores[k]);
    endtask

    task automatic run_program(input string name, input int expected_redirects = 0,
                               input bit require_overlap = 0, input int gap = -1);
        bit single_finished, pipe_finished, short_gap;
        int drain_cycles;

        test_name = name;
        short_gap = gap >= 0 && gap < 3;
        rst = 1;
        single_reg_count = 0;
        pipe_reg_count = 0;
        single_store_count = 0;
        pipe_store_count = 0;
        redirects = 0;
        concurrent_accesses = 0;
        cycle = 0;
        single_finished = 0;
        pipe_finished = 0;
        drain_cycles = 0;

        @(negedge clk); // Let the DUTs finish startup file I/O before installing this program.
        foreach (program_words[k]) begin
            single_cycle.DP.InstMem.mem_inst[k] = program_words[k];
            pipe.Frontend.InstMem.mem_inst[k] = program_words[k];
        end
        foreach (initial_mem[k]) begin
            single_cycle.DP.data_mem.mem_data[k] = initial_mem[k];
            pipe.Backend.mem_data[k] = initial_mem[k];
        end
        @(posedge clk);
        #1;
        check("reset PC", pipe.Frontend.pc, 32'b0);
        check("reset stage validity", {pipe.Frontend.id_valid, pipe.ex_valid,
                                      pipe.Backend.mem_valid, pipe.Backend.wb_valid}, 4'b0);
        check("reset redirect and write gates", {pipe.redirect_valid, pipe.wb_write}, 2'b0);
        check("single-cycle initial DONE", single_done, 32'b0);
        check("pipeline initial DONE", pipe_done, 32'b0);

        @(negedge clk);
        rst = 0;
        while (drain_cycles < 5 && cycle < MaxCycles) begin
            @(posedge clk);
            cycle++;
            record_effects();
            check_pipeline_edge();
            if (!single_finished && single_done === 32'd1) begin
                check("single-cycle result when DONE asserts", single_result, expected_mem[ResultWord]);
                single_finished = 1;
            end
            if (!pipe_finished && pipe_done === 32'd1) begin
                check("pipeline result when DONE asserts", pipe_result, expected_mem[ResultWord]);
                pipe_finished = 1;
            end
            if (single_finished && pipe_finished) drain_cycles++;
        end
        if (drain_cycles < 5)
            $fatal(1, "FAIL [%s] timeout after %0d cycles (single DONE=%h, pipeline DONE=%h)",
                   test_name, cycle, single_done, pipe_done);

        check_architecture(short_gap);
        check("EX redirects before the terminal loop", redirects, expected_redirects);
        if (require_overlap) check("IF/MEM memory overlap observed", concurrent_accesses > 0, 1'b1);
        check("single-cycle out1", single_result, expected_mem[ResultWord]);
        check("pipeline out1", pipe_result, expected_mem[ResultWord]);
        check("single-cycle out2", single_done, 32'd1);
        check("pipeline out2", pipe_done, 32'd1);

        if (gap >= 0)
            $display("PASS %-19s r2 single=%0d pipeline=%0d (%0d cycles)", name,
                     single_cycle.DP.RegFile.register[2], pipe.Frontend.RegFile.register[2], cycle);
        else
            $display("PASS %-19s %0d register writes, %0d stores, %0d redirects, %0d IF/MEM overlaps (%0d cycles)",
                     name, pipe_reg_count, pipe_store_count, redirects, concurrent_accesses, cycle);
    endtask

    initial begin
        arithmetic_program();
        run_program("arithmetic and shifts");
        memory_program();
        run_program("memory and ordering", 0, 1);
        control_program();
        run_program("control and flush", 7);

        for (int gap = 0; gap <= 3; gap++) begin
            dependency_program(0, gap);
            run_program($sformatf("ALU RAW gap %0d", gap), 0, 0, gap);
            dependency_program(1, gap);
            run_program($sformatf("load RAW gap %0d", gap), 0, 0, gap);
        end

        $display("PASS 5 equivalent runs, 6 expected stale-read controls, %0d checked pipeline edges", checked_cycles);
        $display("PART 2 VERIFICATION PASS");
        $finish;
    end
endmodule
