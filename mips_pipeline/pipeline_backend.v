`timescale 1ns/1ns

module pipeline_backend(
    input clk,
    input rst,
    input ex_valid,
    input [31:0] ex_pc_plus4,
    input [31:0] ex_operand_a,
    input [31:0] ex_operand_b,
    input [31:0] ex_store_data,
    input [31:0] ex_immediate,
    input [25:0] ex_jump_index,
    input [4:0] ex_rt,
    input [4:0] ex_rd,
    input [1:0] ex_reg_dst,
    input [3:0] ex_alu_op,
    input [1:0] ex_jump,
    input ex_branch,
    input ex_branch_not_equal,
    input ex_mem_read,
    input ex_mem_write,
    input ex_mem_to_reg,
    input ex_link,
    input ex_reg_write,

    output redirect_valid,
    output [31:0] redirect_pc,
    output wb_write,
    output reg [4:0] wb_dest,
    output reg [31:0] wb_data,
    output [31:0] out1,
    output [31:0] out2
);
    // EX: evaluate the operation, select the destination, and resolve control flow.
    wire [31:0] ex_result;
    wire ex_zero;
    wire [4:0] ex_dest = ex_reg_dst[1] ? 5'd31 : (ex_reg_dst[0] ? ex_rd : ex_rt);
    wire ex_taken = ex_branch && (ex_branch_not_equal ? !ex_zero : ex_zero);
    wire [31:0] ex_branch_target = ex_pc_plus4 + (ex_immediate << 2);
    wire [31:0] ex_jump_target = {ex_pc_plus4[31:28], ex_jump_index, 2'b00};

    alu ALU(
        .data1(ex_operand_a), .data2(ex_operand_b), .alu_op(ex_alu_op),
        .alu_result(ex_result), .zero_flag(ex_zero)
    );

    assign redirect_valid = !rst && ex_valid && (ex_taken || ex_jump != 2'b00);
    assign redirect_pc = ex_jump[1] ? ex_operand_a :
                         ex_jump[0] ? ex_jump_target : ex_branch_target;

    // EX/MEM: keep the address/result, store value, destination, and remaining controls.
    reg mem_valid;
    reg [31:0] mem_result, mem_store_data, mem_pc_plus4;
    reg [4:0] mem_dest;
    reg mem_read, mem_write, mem_to_reg, mem_link, mem_reg_write;

    always @(posedge clk) begin
        mem_valid <= !rst && ex_valid;
        if (!rst && ex_valid) begin
            mem_result <= ex_result;
            mem_store_data <= ex_store_data;
            mem_pc_plus4 <= ex_pc_plus4;
            mem_dest <= ex_dest;
            mem_read <= ex_mem_read;
            mem_write <= ex_mem_write;
            mem_to_reg <= ex_mem_to_reg;
            mem_link <= ex_link;
            mem_reg_write <= ex_reg_write;
        end
    end

    // MEM: use the Part 1 word layout and binary data initialization format.
    reg [31:0] mem_data [0:511];
    wire [31:0] mem_word_index = mem_result >> 2;
    wire [31:0] mem_load_data = mem_valid && mem_read ? mem_data[mem_word_index] : 32'b0;
    wire [31:0] mem_wb_value = mem_link ? mem_pc_plus4 : (mem_to_reg ? mem_load_data : mem_result);

    initial $readmemb("datamemory.txt", mem_data);

    always @(posedge clk) begin
        if (!rst && mem_valid && mem_write)
            mem_data[mem_word_index] <= mem_store_data;
    end

    assign out1 = mem_data[500];
    assign out2 = mem_data[501];

    // The MEM/WB register holds the chosen value, destination, and write enable.
    reg wb_valid, wb_reg_write;

    always @(posedge clk) begin
        wb_valid <= !rst && mem_valid;
        if (!rst && mem_valid) begin
            wb_dest <= mem_dest;
            wb_data <= mem_wb_value;
            wb_reg_write <= mem_reg_write;
        end
    end

    assign wb_write = !rst && wb_valid && wb_reg_write;
endmodule
