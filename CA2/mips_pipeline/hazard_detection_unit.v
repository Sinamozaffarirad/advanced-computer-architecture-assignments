`timescale 1ns/1ns

// Load-use hazard detection.
// Stalls the pipeline for one cycle when the instruction in EX is a load whose
// destination is used by the instruction in ID.
module hazard_detection_unit(
    input ex_mem_read,
    input ex_valid,
    input [4:0] ex_rt,
    input [4:0] id_rs,
    input [4:0] id_rt,
    input id_valid,
    input redirect_valid,
    output stall
);
    assign stall = !redirect_valid && id_valid && ex_valid && ex_mem_read &&
                   (ex_rt != 5'd0) && ((ex_rt == id_rs) || (ex_rt == id_rt));
endmodule
