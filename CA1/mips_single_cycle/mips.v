module mips(
	clk,
	rst,
	out1,
	out2
	);
	input 					clk,rst;
	output wire [31:0] 		out1,out2;

	wire 		[5:0] 		opcode,func;
	wire 		[1:0]		RegDst,Jmp,ExtSel;
	wire 					DataC,Regwrite,AluSrc,Branch,BranchNotEqual,MemRead,MemWrite,MemtoReg,ASrc;
	wire 		[3:0]		AluOperation;

	controller CU(
		.clk(clk),
		.rst(rst),
		.opcode(opcode),
		.func(func),
		.RegDst(RegDst),
		.Jmp(Jmp),
		.DataC(DataC),
		.Regwrite(Regwrite),
		.AluSrc(AluSrc),
		.ASrc(ASrc),
		.Branch(Branch),
		.BranchNotEqual(BranchNotEqual),
		.MemRead(MemRead),
		.MemWrite(MemWrite),
		.MemtoReg(MemtoReg),
		.ExtSel(ExtSel),
		.AluOperation(AluOperation)
	);

	data_path DP(
		.clk(clk),
		.rst(rst),
		.RegDst(RegDst),
		.Jmp(Jmp),
		.DataC(DataC),
		.RegWrite(Regwrite),
		.AluSrc(AluSrc),
		.Branch(Branch),
		.BranchNotEqual(BranchNotEqual),
		.MemRead(MemRead),
		.MemWrite(MemWrite),
		.MemtoReg(MemtoReg),
		.ExtSel(ExtSel),
		.AluOperation(AluOperation),
		.ASrc(ASrc),
		.func(func),
		.opcode(opcode),
		.out1(out1),
		.out2(out2)
	);
endmodule
