`timescale 1ns/1ns

module data_path(
    input clk,
    input rst,
    input [1:0] RegDst,
    input [1:0] Jmp,
    input DataC,
    input RegWrite,
    input AluSrc,
    input Branch,
    input BranchNotEqual,
    input MemRead,
    input MemWrite,
    input MemtoReg,
    input [1:0] ExtSel,
    input [3:0] AluOperation,
    input ASrc,
    output [5:0] func,
    output [5:0] opcode,
    output [31:0] out1,
    output [31:0] out2
);

    wire [31:0] in_pc;
    wire [31:0] out_pc;
    wire [31:0] instruction;
    wire [31:0] write_data_reg;
    wire [31:0] read_data1_reg;
    wire [31:0] read_data2_reg;
    wire [31:0] pc_adder;
    wire [31:0] mem_read_data;
    wire [31:0] inst_extended;
    wire [31:0] alu_input1;
    wire [31:0] alu_input2;
    wire [31:0] alu_result;
    wire [31:0] read_data_mem;
    wire [31:0] shifted_inst_extended;
    wire [31:0] out_adder2;
    wire [31:0] out_branch;
    wire [31:0] jump_target;
    wire [4:0] write_reg;
    wire zero;
    wire branch_taken;

    pc PC(
        .clk(clk), .rst(rst), .in(in_pc), .out(out_pc)
    );

    adder adder_of_pc(
        .clk(clk), .data1(out_pc), .data2(32'd4), .sum(pc_adder)
    );

    adder adder2(
        .clk(clk), .data1(pc_adder), .data2(shifted_inst_extended), .sum(out_adder2)
    );

    mux2_to_1 #(.num_bit(32)) alu_input1_mux(
        .clk(clk), .data1(read_data1_reg),
        .data2({27'b0, instruction[10:6]}),
        .sel(ASrc), .out(alu_input1)
    );

    mux2_to_1 #(.num_bit(32)) alu_mux(
        .clk(clk), .data1(read_data2_reg), .data2(inst_extended),
        .sel(AluSrc), .out(alu_input2)
    );

    alu ALU(
        .data1(alu_input1), .data2(alu_input2), .alu_op(AluOperation),
        .alu_result(alu_result), .zero_flag(zero)
    );

    inst_memory InstMem(
        .clk(clk), .rst(rst), .adr(out_pc), .instruction(instruction)
    );

    reg_file RegFile(
        .clk(clk), .rst(rst), .RegWrite(RegWrite),
        .read_reg1(instruction[25:21]), .read_reg2(instruction[20:16]),
        .write_reg(write_reg), .write_data(write_data_reg),
        .read_data1(read_data1_reg), .read_data2(read_data2_reg)
    );

    data_memory data_mem(
        .clk(clk), .rst(rst), .mem_read(MemRead), .mem_write(MemWrite),
        .adr(alu_result), .write_data(read_data2_reg),
        .read_data(read_data_mem), .out1(out1), .out2(out2)
    );

    mux3_to_1 #(.num_bit(5)) mux3_reg_file(
        .clk(clk), .data1(instruction[20:16]), .data2(instruction[15:11]),
        .data3(5'd31), .sel(RegDst), .out(write_reg)
    );

    imm_extender imm_ext(
        .imm(instruction[15:0]), .ExtSel(ExtSel), .extended(inst_extended)
    );

    assign shifted_inst_extended = inst_extended << 2;

    assign branch_taken = Branch && (BranchNotEqual ? ~zero : zero);

    mux2_to_1 #(.num_bit(32)) mux2_branch(
        .clk(clk), .data1(pc_adder), .data2(out_adder2),
        .sel(branch_taken), .out(out_branch)
    );

    // Waterloo J/JAL use a signed word displacement from PC+4.
    assign jump_target = pc_adder + {{4{instruction[25]}}, instruction[25:0], 2'b00};

    mux3_to_1 #(.num_bit(32)) mux3_jmp(
        .clk(clk), .data1(out_branch), .data2(jump_target),
        .data3(read_data1_reg), .sel(Jmp), .out(in_pc)
    );

    mux2_to_1 #(.num_bit(32)) mux_of_mem(
        .clk(clk), .data1(alu_result), .data2(read_data_mem),
        .sel(MemtoReg), .out(mem_read_data)
    );

    mux2_to_1 #(.num_bit(32)) mux2_reg_file(
        .clk(clk), .data1(mem_read_data), .data2(pc_adder),
        .sel(DataC), .out(write_data_reg)
    );

    assign func = instruction[5:0];
    assign opcode = instruction[31:26];

endmodule
