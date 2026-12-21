`timescale 1ns/1ns

// Forwarding unit for the EX stage.
// Selects the most recent value for each ALU operand:
//   2'b00 : value from the register file (ID/EX)
//   2'b10 : EX/MEM result (previous instruction)
//   2'b01 : WB data (two instructions back)
module forwarding_unit(
    input [4:0] ex_rs,
    input [4:0] ex_rt,
    input [4:0] mem_dest,
    input mem_reg_write,
    input mem_valid,
    input [4:0] wb_dest,
    input wb_reg_write,
    input wb_valid,
    output reg [1:0] forward_a,
    output reg [1:0] forward_b
);
    always @(*) begin
        forward_a = 2'b00;
        forward_b = 2'b00;

        if (mem_valid && mem_reg_write && mem_dest != 5'd0 && mem_dest == ex_rs)
            forward_a = 2'b10;
        else if (wb_valid && wb_reg_write && wb_dest != 5'd0 && wb_dest == ex_rs)
            forward_a = 2'b01;

        if (mem_valid && mem_reg_write && mem_dest != 5'd0 && mem_dest == ex_rt)
            forward_b = 2'b10;
        else if (wb_valid && wb_reg_write && wb_dest != 5'd0 && wb_dest == ex_rt)
            forward_b = 2'b01;
    end
endmodule
