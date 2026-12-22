# Advanced Computer Architecture — Assignment 1

Single-cycle and five-stage pipelined MIPS processors for the University of Tehran. The two cores share an instruction decoder. Programs for the pipeline use independent instructions and NOPs to space dependent operations.

**Team:** Sina Mozaffari Rad and Fazel Fallah

[Assignment specification](ACA_CA1.pdf) · [Final report](report/ACA_CA1_Report.pdf) · [CA2](https://github.com/Sinamozaffarirad/advanced-computer-architecture-assignments/tree/main)

## Project layout

| Assignment part | Location | Contents |
| --- | --- | --- |
| 1 — Instructions | [`mips_single_cycle/`](mips_single_cycle/) | Single-cycle processor, shared RTL and `Tb.v`, which checks the required instructions. |
| 2 — Pipeline | [`mips_pipeline/`](mips_pipeline/) | Five-stage processor. [`verification/`](mips_pipeline/verification/) contains the testbench and runner for stage checks, final-state comparisons, and NOP spacing tests. |
| 3 — Application | [`Part3_&_Part4/`](Part3_%26_Part4/) | `dot_product.asm` and the instruction and data memory images. |
| 4 — Automatic checker | [`tb_part3_dot_product.sv`](Part3_%26_Part4/tb_part3_dot_product.sv) | Runs the pipelined processor and reports PASS or FAIL against a dot product of 70. |
| Report | [`report/`](report/) | Final PDF, LaTeX source, and figures. |

## Run the checks

Use PowerShell from the project root with QuestaSim's `vlib`, `vlog`, and `vsim` on `PATH`.

### Part 2 — Pipeline verification

```powershell
.\mips_pipeline\verification\verify_pipeline.ps1
```

The runner prints `PART 2 VERIFICATION PASS` when the directed programs, register and memory comparisons, and NOP spacing tests pass.

### Parts 1, 3, and 4 — Instruction and application checks

The commands below work in a temporary directory because the single-cycle memory model writes its local `datamemory.txt` at startup.

```powershell
$project = (Get-Location).Path
$application = 'Part3_&_Part4'
$run = Join-Path ([System.IO.Path]::GetTempPath()) ('aca-ca1-' + [guid]::NewGuid())
New-Item -ItemType Directory -Path $run | Out-Null
Copy-Item -LiteralPath "$application/instructionmemory.txt", "$application/datamemory.txt" -Destination $run

$sources = @(
    'mips_single_cycle/ELMNTS1.v'
    'mips_single_cycle/cntrlr.v'
    'mips_single_cycle/datapath.v'
    'mips_single_cycle/mips.v'
    'mips_single_cycle/Tb.v'
    'mips_pipeline/pipeline_frontend.v'
    'mips_pipeline/pipeline_backend.v'
    'mips_pipeline/mips_pipeline.v'
    "$application/tb_part3_dot_product.sv"
) | ForEach-Object { Join-Path $project $_ }

Push-Location -LiteralPath $run
try {
    vlib work
    vlog -sv -work work @sources
    if ($LASTEXITCODE -ne 0) { throw 'QuestaSim compilation failed.' }
    vsim -c -onfinish stop work.Tb -do 'run -all; quit -f'
    Copy-Item -LiteralPath (Join-Path $project "$application/datamemory.txt") -Destination . -Force
    vsim -c -onfinish stop work.tb_part3_dot_product -do 'run -all; quit -f'
} finally {
    Pop-Location
}
```

The Part 1 testbench completes 44 comparisons. The dot-product checker expects `out1 = 70` and `out2 = 1` for the supplied vectors. The instruction image is hexadecimal and the data image is binary.

## Instruction encodings

Both cores use the [Waterloo MIPS encoding reference](https://student.cs.uwaterloo.ca/~isg/res/mips/opcodes) for the instructions it lists. The assignment also requires `lui`, which uses the [MIPS32 opcode `0x0F`](https://pages.hmc.edu/jspjut/class/f2013/e155/docs/MIPS32InstructionSet.pdf#page=150). The extra `j` and `jal` instructions use the signed PC-relative displacement specified by Waterloo.
