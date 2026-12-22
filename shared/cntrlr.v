// Waterloo MIPS encodings. LUI uses the MIPS32 Load Upper Immediate opcode.
`define RT     6'b000000
`define addi   6'b001000
`define slti   6'b001010
`define lw     6'b100011
`define sw     6'b101011
`define beq    6'b000100
`define bne    6'b000101
`define andi   6'b001100
`define ori    6'b001101
`define xori   6'b001110
`define lui    6'b001111
`define j      6'b000010
`define jal    6'b000011
`define jr     6'b001000  // R-type function code

module controller(
	clk,
	rst,
	opcode,
	func,
	RegDst,
	Jmp,
	DataC,
	Regwrite,
	AluSrc,
	ASrc,
	Branch,
	BranchNotEqual,
	MemRead,
	MemWrite,
	MemtoReg,
	ExtSel,
	AluOperation
);
	input              clk, rst;
	input      [5:0]   opcode, func;
	output reg [1:0]   RegDst, Jmp, ExtSel;
	output reg         DataC, Regwrite, AluSrc, ASrc, Branch, BranchNotEqual, MemRead, MemWrite, MemtoReg;
	output reg [3:0]   AluOperation;

	always @(opcode, func) begin
		// Default assignments to prevent latches and unknown states
		{RegDst, Jmp, ExtSel, DataC, Regwrite, AluSrc, ASrc, Branch, BranchNotEqual, MemRead, MemWrite, MemtoReg, AluOperation} = 0;
		
		case (opcode) 
			`RT: begin
				RegDst = 2'b01; // rd is destination for R-type
				Regwrite = 1;
				case (func)
					6'b100000: AluOperation = 4'b0010; // add
					6'b100010: AluOperation = 4'b0011; // sub
					6'b100100: AluOperation = 4'b0000; // and
					6'b100101: AluOperation = 4'b0001; // or
					6'b100110: AluOperation = 4'b0101; // xor
					6'b100111: AluOperation = 4'b0110; // nor
					6'b101010: AluOperation = 4'b0100; // slt
					6'b000000: begin                   // sll
						AluOperation = 4'b0111;
						ASrc = 1;
					end
					6'b000010: begin                   // srl
						AluOperation = 4'b1000;
						ASrc = 1;
					end
					6'b000011: begin                   // sra
						AluOperation = 4'b1001;
						ASrc = 1;
					end
					`jr: begin
						Regwrite = 0;                  // jr does not write to registers
						Jmp = 2'b10;
					end
					default:   AluOperation = 4'b0000;
				endcase
			end

			`addi: begin
				Regwrite = 1;
				AluSrc = 1;
				ExtSel = 2'b00; // sign-extend
				AluOperation = 4'b0010; // add
			end

			`slti: begin
				Regwrite = 1;
				AluSrc = 1;
				ExtSel = 2'b00; // sign-extend
				AluOperation = 4'b0100; // slt
			end

			`andi: begin
				Regwrite = 1;
				AluSrc = 1;
				ExtSel = 2'b01; // zero-extend
				AluOperation = 4'b0000; // and
			end

			`ori: begin
				Regwrite = 1;
				AluSrc = 1;
				ExtSel = 2'b01; // zero-extend
				AluOperation = 4'b0001; // or
			end

			`xori: begin
				Regwrite = 1;
				AluSrc = 1;
				ExtSel = 2'b01; // zero-extend
				AluOperation = 4'b0101; // xor
			end

			`lui: begin
				Regwrite = 1;
				AluSrc = 1;
				ExtSel = 2'b10; // lui extension (upper immediate)
				AluOperation = 4'b1010; // pass data2
			end

			`lw: begin
				Regwrite = 1;
				AluSrc = 1;
				ExtSel = 2'b00; // sign-extend
				AluOperation = 4'b0010; // add
				MemRead = 1;
				MemtoReg = 1;
			end

			`sw: begin
				AluSrc = 1;
				ExtSel = 2'b00; // sign-extend
				AluOperation = 4'b0010; // add
				MemWrite = 1;
			end

			`beq: begin
				AluOperation = 4'b0011; // sub for comparison
				Branch = 1;
			end

			`bne: begin
				AluOperation = 4'b0011; // sub for comparison
				Branch = 1;
				BranchNotEqual = 1;
			end

			`j: begin
				Jmp = 2'b01; // jump target
			end

			`jal: begin
				RegDst = 2'b10; // register $31
				DataC = 1;      // PC+4 to register
				Regwrite = 1;
				Jmp = 2'b01;    // jump target
			end

			default: begin
				// Safe defaults for undefined opcodes
			end
		endcase
	end
endmodule
