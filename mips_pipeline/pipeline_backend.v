`timescale 1ns/1ns

module pipeline_backend(
    input clk,
    input rst,
    input ex_valid,
    input [31:0] ex_pc_plus4,
    input [31:0] ex_rs_value,
    input [31:0] ex_rt_value,
    input [31:0] ex_immediate,
    input [25:0] ex_jump_offset,
    input [4:0] ex_shamt,
    input [4:0] ex_rs,
    input [4:0] ex_rt,
    input [4:0] ex_rd,
    input [1:0] ex_reg_dst,
    input [3:0] ex_alu_op,
    input ex_alu_src,
    input ex_a_src,
    input [1:0] ex_jump,
    input ex_branch,
    input ex_branch_not_equal,
    input ex_mem_read,
    input ex_mem_write,
    input [1:0] ex_result_src,
    input ex_reg_write,

    output redirect_valid,
    output [31:0] redirect_pc,
    output wb_write,
    output reg [4:0] wb_dest,
    output [31:0] wb_data,
    output [31:0] out1,
    output [31:0] out2
);

    // Forwarded operands (driven by the forwarding muxes further below)
    wire [31:0] ex_rs_forwarded, ex_rt_forwarded;

    // EX Stage: ALU operands and execution
    wire [31:0] ex_operand_a = ex_a_src ? {27'b0, ex_shamt} : ex_rs_forwarded;
    wire [31:0] ex_operand_b = ex_alu_src ? ex_immediate : ex_rt_forwarded;
    wire [31:0] ex_result;
    wire ex_zero;
    wire [4:0] ex_dest = ex_reg_dst[1] ? 5'd31 : (ex_reg_dst[0] ? ex_rd : ex_rt);
    wire ex_taken = ex_branch && (ex_branch_not_equal ? !ex_zero : ex_zero);
    wire [31:0] ex_branch_target = ex_pc_plus4 + (ex_immediate << 2);
    wire [31:0] ex_jump_target = ex_pc_plus4 + {{4{ex_jump_offset[25]}}, ex_jump_offset, 2'b00};

    alu ALU(
        .data1(ex_operand_a),
        .data2(ex_operand_b),
        .alu_op(ex_alu_op),
        .alu_result(ex_result),
        .zero_flag(ex_zero)
    );

    assign redirect_valid = !rst && ex_valid && (ex_taken || (ex_jump != 2'b00));
    assign redirect_pc = ex_jump[1] ? ex_rs_forwarded :
                         ex_jump[0] ? ex_jump_target : ex_branch_target;

    // EX/MEM Pipeline Registers
    reg mem_valid;
    reg [31:0] mem_result, mem_store_data, mem_pc_plus4;
    reg [4:0] mem_dest;
    reg mem_read, mem_write, mem_reg_write;
    reg [1:0] mem_result_src;

    always @(posedge clk) begin
        if (rst) begin
            mem_valid      <= 1'b0;
            mem_result     <= 32'b0;
            mem_store_data <= 32'b0;
            mem_pc_plus4   <= 32'b0;
            mem_dest       <= 5'b0;
            mem_read       <= 1'b0;
            mem_write      <= 1'b0;
            mem_result_src <= 2'b0;
            mem_reg_write  <= 1'b0;
        end else begin
            mem_valid      <= ex_valid;
            mem_result     <= ex_result;
            mem_store_data <= ex_rt_forwarded;
            mem_pc_plus4   <= ex_pc_plus4;
            mem_dest       <= ex_dest;
            mem_read       <= ex_mem_read;
            mem_write      <= ex_mem_write;
            mem_result_src <= ex_result_src;
            mem_reg_write  <= ex_reg_write;
        end
    end

    // MEM Stage: Memory access
    reg [31:0] mem_data [0:511];
    wire [31:0] mem_word_index = mem_result >> 2;
    wire [31:0] mem_load_data = (mem_valid && mem_read) ? mem_data[mem_word_index] : 32'b0;

    initial begin
        $readmemb("datamemory.txt", mem_data);
    end

    always @(posedge clk) begin
        if (!rst && mem_valid && mem_write) begin
            mem_data[mem_word_index] <= mem_store_data;
        end
    end

    assign out1 = mem_data[500];
    assign out2 = mem_data[501];

    // MEM/WB Pipeline Registers
    reg wb_valid, wb_reg_write;
    reg [31:0] wb_result, wb_load_data, wb_pc_plus4;
    reg [1:0] wb_result_src;

    // Forwarding unit: selects the newest value for each ALU operand
    wire [1:0] forward_a, forward_b;
    forwarding_unit Forward(
        .ex_rs(ex_rs),
        .ex_rt(ex_rt),
        .mem_dest(mem_dest),
        .mem_reg_write(mem_reg_write),
        .mem_valid(mem_valid),
        .wb_dest(wb_dest),
        .wb_reg_write(wb_reg_write),
        .wb_valid(wb_valid),
        .forward_a(forward_a),
        .forward_b(forward_b)
    );

    assign ex_rs_forwarded = (forward_a == 2'b10) ? mem_result :
                             (forward_a == 2'b01) ? wb_data    : ex_rs_value;
    assign ex_rt_forwarded = (forward_b == 2'b10) ? mem_result :
                             (forward_b == 2'b01) ? wb_data    : ex_rt_value;

    always @(posedge clk) begin
        if (rst) begin
            wb_valid      <= 1'b0;
            wb_dest       <= 5'b0;
            wb_result     <= 32'b0;
            wb_load_data  <= 32'b0;
            wb_pc_plus4   <= 32'b0;
            wb_result_src <= 2'b0;
            wb_reg_write  <= 1'b0;
        end else begin
            wb_valid      <= mem_valid;
            wb_dest       <= mem_dest;
            wb_result     <= mem_result;
            wb_load_data  <= mem_load_data;
            wb_pc_plus4   <= mem_pc_plus4;
            wb_result_src <= mem_result_src;
            wb_reg_write  <= mem_reg_write;
        end
    end

    // WB Stage: Multiplexer selection for write-back data
    mux3_to_1 #(.num_bit(32)) ResultMux(
        .clk(clk),
        .data1(wb_result),
        .data2(wb_load_data),
        .data3(wb_pc_plus4),
        .sel(wb_result_src),
        .out(wb_data)
    );

    assign wb_write = !rst && wb_valid && wb_reg_write;

endmodule
