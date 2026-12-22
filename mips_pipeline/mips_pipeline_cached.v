`timescale 1ns/1ns

module mips_pipeline_cached(
    input clk,
    input rst,
    output [31:0] out1,
    output [31:0] out2
);
    wire redirect_valid, wb_write;
    wire [31:0] redirect_pc, wb_data;
    wire [4:0] wb_dest;

    wire ex_valid, ex_branch, ex_branch_not_equal;
    wire ex_mem_read, ex_mem_write, ex_reg_write, ex_alu_src, ex_a_src;
    wire [31:0] ex_pc_plus4, ex_rs_value, ex_rt_value, ex_immediate;
    wire [25:0] ex_jump_offset;
    wire [4:0] ex_rs, ex_rt, ex_rd, ex_shamt;
    wire [1:0] ex_reg_dst, ex_jump, ex_result_src;
    wire [3:0] ex_alu_op;

    pipeline_frontend_cached Frontend(
        .clk(clk), .rst(rst), .redirect_valid(redirect_valid), .redirect_pc(redirect_pc),
        .wb_write(wb_write), .wb_dest(wb_dest), .wb_data(wb_data),
        .ex_valid(ex_valid), .ex_pc_plus4(ex_pc_plus4), .ex_rs_value(ex_rs_value),
        .ex_rt_value(ex_rt_value), .ex_immediate(ex_immediate), .ex_shamt(ex_shamt),
        .ex_jump_offset(ex_jump_offset), .ex_rs(ex_rs), .ex_rt(ex_rt), .ex_rd(ex_rd), .ex_reg_dst(ex_reg_dst),
        .ex_alu_op(ex_alu_op), .ex_alu_src(ex_alu_src), .ex_a_src(ex_a_src),
        .ex_jump(ex_jump), .ex_branch(ex_branch),
        .ex_branch_not_equal(ex_branch_not_equal), .ex_mem_read(ex_mem_read),
        .ex_mem_write(ex_mem_write), .ex_result_src(ex_result_src), .ex_reg_write(ex_reg_write)
    );

    pipeline_backend Backend(
        .clk(clk), .rst(rst), .ex_valid(ex_valid), .ex_pc_plus4(ex_pc_plus4),
        .ex_rs_value(ex_rs_value), .ex_rt_value(ex_rt_value), .ex_immediate(ex_immediate),
        .ex_jump_offset(ex_jump_offset), .ex_shamt(ex_shamt), .ex_rs(ex_rs), .ex_rt(ex_rt), .ex_rd(ex_rd),
        .ex_reg_dst(ex_reg_dst), .ex_alu_op(ex_alu_op), .ex_alu_src(ex_alu_src),
        .ex_a_src(ex_a_src), .ex_jump(ex_jump), .ex_branch(ex_branch),
        .ex_branch_not_equal(ex_branch_not_equal), .ex_mem_read(ex_mem_read),
        .ex_mem_write(ex_mem_write), .ex_result_src(ex_result_src),
        .ex_reg_write(ex_reg_write), .redirect_valid(redirect_valid),
        .redirect_pc(redirect_pc), .wb_write(wb_write), .wb_dest(wb_dest), .wb_data(wb_data),
        .out1(out1), .out2(out2)
    );
endmodule
