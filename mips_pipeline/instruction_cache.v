`timescale 1ns/1ns

module instruction_cache(
    input clk,
    input rst,
    input req_valid,
    input [31:0] req_addr,
    output resp_valid,
    output [31:0] resp_data,

    output mem_req_valid,
    input mem_req_ready,
    output [31:0] mem_req_addr,
    input mem_resp_valid,
    input [31:0] mem_resp_data
);
    reg [3:0] valid;
    reg [27:0] tag [0:3];
    reg [31:0] data [0:3];
    reg pending;
    reg [31:0] miss_addr;

    wire [1:0] index = req_addr[3:2];
    wire hit = valid[index] && (tag[index] == req_addr[31:4]);

    assign mem_req_valid = req_valid && !pending && !hit;
    assign mem_req_addr = req_addr;

    // A redirect can change the fetch PC before the fill arrives.
    assign resp_valid = req_valid && (pending ? (mem_resp_valid && miss_addr == req_addr) : hit);
    assign resp_data = pending ? mem_resp_data : data[index];

    always @(posedge clk) begin
        if (rst) begin
            valid   <= 4'b0;
            pending <= 1'b0;
        end else if (mem_req_valid && mem_req_ready) begin
            pending   <= 1'b1;
            miss_addr <= req_addr;
        end else if (pending && mem_resp_valid) begin
            valid[miss_addr[3:2]] <= 1'b1;
            tag[miss_addr[3:2]]   <= miss_addr[31:4];
            data[miss_addr[3:2]]  <= mem_resp_data;
            pending <= 1'b0;
        end
    end
endmodule
