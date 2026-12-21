`timescale 1ns/1ns

module instruction_memory #(parameter DEPTH = 256)(
    input clk,
    input rst,
    input req_valid,
    output req_ready,
    input [31:0] req_addr,
    output reg resp_valid,
    output reg [31:0] resp_data
);
    reg [31:0] mem_inst [0:DEPTH-1];
    reg [29:0] word_index;
    reg [1:0] delay_count;

    initial begin
        $readmemh("instructionmemory.txt", mem_inst);
    end

    // The cache always accepts the response.
    assign req_ready = !rst && (delay_count == 0) && !resp_valid;

    always @(posedge clk) begin
        if (rst) begin
            delay_count <= 0;
            resp_valid  <= 1'b0;
            resp_data   <= 32'b0;
        end else begin
            resp_valid <= 1'b0;
            if (req_valid && req_ready) begin
                word_index  <= req_addr[31:2];
                delay_count <= 2;
            end else if (delay_count != 0) begin
                delay_count <= delay_count - 1'b1;
                if (delay_count == 1) begin
                    resp_valid <= 1'b1;
                    resp_data  <= (word_index < DEPTH) ? mem_inst[word_index] : 32'b0;
                end
            end
        end
    end
endmodule
