`timescale 1ns/1ns

module pipeline_frontend_cached(
    input clk,
    input rst,
    input redirect_valid,
    input [31:0] redirect_pc,
    input wb_write,
    input [4:0] wb_dest,
    input [31:0] wb_data,
    output reg ex_valid,
    output reg [31:0] ex_pc_plus4,
    output reg [31:0] ex_rs_value,
    output reg [31:0] ex_rt_value,
    output reg [31:0] ex_immediate,
    output reg [25:0] ex_jump_offset,
    output reg [4:0] ex_shamt,
    output reg [4:0] ex_rs,
    output reg [4:0] ex_rt,
    output reg [4:0] ex_rd,
    output reg [1:0] ex_reg_dst,
    output reg [3:0] ex_alu_op,
    output reg ex_alu_src,
    output reg ex_a_src,
    output reg [1:0] ex_jump,
    output reg ex_branch,
    output reg ex_branch_not_equal,
    output reg ex_mem_read,
    output reg ex_mem_write,
    output reg [1:0] ex_result_src,
    output reg ex_reg_write
);

    // IF Stage: PC and Instruction Fetch
    reg [31:0] pc;
    wire [31:0] pc_plus4 = pc + 32'd4;
    wire [31:0] instruction;
    reg [31:0] id_instruction, id_pc_plus4;
    reg id_valid;
    wire stall, instruction_valid;
    wire fetch = !rst && !redirect_valid && !stall;
    wire mem_req_valid, mem_req_ready, mem_resp_valid;
    wire [31:0] mem_req_addr, mem_resp_data;

    instruction_cache ICache(
        .clk(clk), .rst(rst),
        .req_valid(fetch), .req_addr(pc),
        .resp_valid(instruction_valid), .resp_data(instruction),
        .mem_req_valid(mem_req_valid), .mem_req_ready(mem_req_ready),
        .mem_req_addr(mem_req_addr),
        .mem_resp_valid(mem_resp_valid), .mem_resp_data(mem_resp_data)
    );

    instruction_memory InstMem(
        .clk(clk), .rst(rst),
        .req_valid(mem_req_valid), .req_ready(mem_req_ready), .req_addr(mem_req_addr),
        .resp_valid(mem_resp_valid), .resp_data(mem_resp_data)
    );

    always @(posedge clk) begin
        if (rst || redirect_valid) begin
            pc             <= rst ? 32'b0 : redirect_pc;
            id_valid       <= 1'b0;
            id_instruction <= 32'b0;
            id_pc_plus4    <= 32'b0;
        end else if (!stall) begin
            // On a miss, the old ID instruction advances and IF/ID becomes empty.
            id_valid <= instruction_valid;
            if (instruction_valid) begin
                pc             <= pc_plus4;
                id_instruction <= instruction;
                id_pc_plus4    <= pc_plus4;
            end
        end
    end

    // ID Stage: Decode and Register Fetch
    wire [4:0] id_rs = id_instruction[25:21];
    wire [4:0] id_rt = id_instruction[20:16];
    wire [4:0] id_rd = id_instruction[15:11];
    wire [31:0] id_rs_value, id_rt_value, id_immediate;
    wire [1:0] id_reg_dst, id_jump, id_ext_sel;
    wire [3:0] id_alu_op;
    wire id_link, id_reg_write, id_alu_src, id_a_src;
    wire id_branch, id_branch_not_equal, id_mem_read, id_mem_write, id_mem_to_reg;

    // Load-use hazard detection (instruction in EX is a load used by ID)
    hazard_detection_unit HazardDetect(
        .ex_mem_read(ex_mem_read),
        .ex_valid(ex_valid),
        .ex_rt(ex_rt),
        .id_rs(id_rs),
        .id_rt(id_rt),
        .id_valid(id_valid),
        .redirect_valid(redirect_valid),
        .stall(stall)
    );

    controller CU(
        .clk(clk),
        .rst(rst),
        .opcode(id_instruction[31:26]),
        .func(id_instruction[5:0]),
        .RegDst(id_reg_dst),
        .Jmp(id_jump),
        .DataC(id_link),
        .Regwrite(id_reg_write),
        .AluSrc(id_alu_src),
        .ASrc(id_a_src),
        .Branch(id_branch),
        .BranchNotEqual(id_branch_not_equal),
        .MemRead(id_mem_read),
        .MemWrite(id_mem_write),
        .MemtoReg(id_mem_to_reg),
        .ExtSel(id_ext_sel),
        .AluOperation(id_alu_op)
    );

    // Register fetch with WB->ID bypass: the value being written back in this
    // very cycle is not yet visible in the register file (write happens on the
    // clock edge), so it is forwarded directly to the decode stage.
    wire [31:0] rf_read_data1, rf_read_data2;
    reg_file RegFile(
        .clk(clk),
        .rst(rst),
        .RegWrite(wb_write),
        .read_reg1(id_rs),
        .read_reg2(id_rt),
        .write_reg(wb_dest),
        .write_data(wb_data),
        .read_data1(rf_read_data1),
        .read_data2(rf_read_data2)
    );

    assign id_rs_value = (wb_write && wb_dest != 5'd0 && wb_dest == id_rs) ? wb_data : rf_read_data1;
    assign id_rt_value = (wb_write && wb_dest != 5'd0 && wb_dest == id_rt) ? wb_data : rf_read_data2;

    imm_extender ImmExt(
        .imm(id_instruction[15:0]),
        .ExtSel(id_ext_sel),
        .extended(id_immediate)
    );

    // ID/EX Pipeline Registers
    always @(posedge clk) begin
        if (rst || redirect_valid || stall || !id_valid) begin
            ex_valid            <= 1'b0;
            ex_pc_plus4         <= 32'b0;
            ex_rs_value         <= 32'b0;
            ex_rt_value         <= 32'b0;
            ex_immediate        <= 32'b0;
            ex_jump_offset      <= 26'b0;
            ex_shamt            <= 5'b0;
            ex_rs               <= 5'b0;
            ex_rt               <= 5'b0;
            ex_rd               <= 5'b0;
            ex_reg_dst          <= 2'b0;
            ex_alu_op           <= 4'b0;
            ex_alu_src          <= 1'b0;
            ex_a_src            <= 1'b0;
            ex_jump             <= 2'b0;
            ex_branch           <= 1'b0;
            ex_branch_not_equal <= 1'b0;
            ex_mem_read         <= 1'b0;
            ex_mem_write        <= 1'b0;
            ex_result_src       <= 2'b0;
            ex_reg_write        <= 1'b0;
        end else begin
            ex_valid            <= 1'b1;
            ex_pc_plus4         <= id_pc_plus4;
            ex_rs_value         <= id_rs_value;
            ex_rt_value         <= id_rt_value;
            ex_immediate        <= id_immediate;
            ex_jump_offset      <= id_instruction[25:0];
            ex_shamt            <= id_instruction[10:6];
            ex_rs               <= id_rs;
            ex_rt               <= id_rt;
            ex_rd               <= id_rd;
            ex_reg_dst          <= id_reg_dst;
            ex_alu_op           <= id_alu_op;
            ex_alu_src          <= id_alu_src;
            ex_a_src            <= id_a_src;
            ex_jump             <= id_jump;
            ex_branch           <= id_branch;
            ex_branch_not_equal <= id_branch_not_equal;
            ex_mem_read         <= id_mem_read;
            ex_mem_write        <= id_mem_write;
            // 00 = ALU result, 01 = Memory data, 10 = PC+4 (for JAL)
            ex_result_src       <= id_link ? 2'b10 : {1'b0, id_mem_to_reg};
            ex_reg_write        <= id_reg_write;
        end
    end

endmodule
