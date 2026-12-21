# Advanced Computer Architecture — CA2 (Part 1)

Five-stage pipelined MIPS processor (CA1 base) extended with **hardware hazard
handling**: data forwarding, load-use stall, and control-hazard flush. Software
NOPs are no longer required.

## Layout

| Path | Contents |
| --- | --- |
| `mips_pipeline/mips_pipeline.v` | Top level: connects frontend and backend |
| `mips_pipeline/pipeline_frontend.v` | IF + ID stages, IF/ID and ID/EX registers, hazard unit |
| `mips_pipeline/pipeline_backend.v` | EX, MEM, WB stages, EX/MEM and MEM/WB registers, forwarding |
| `mips_pipeline/forwarding_unit.v` | EX-stage operand forwarding (EX/MEM > MEM/WB > register file) |
| `mips_pipeline/hazard_detection_unit.v` | Load-use hazard detector (stall) |
| `shared/ELMNTS1.v` | Shared RTL: ALU, register file, memories, extenders, muxes |
| `shared/cntrlr.v` | Shared instruction decoder (project opcode map) |
| `verification/` | Assembly test program, memory images and testbench |

## Changes relative to CA1

1. **Forwarding unit** (`forwarding_unit.v`): compares `ex_rs`/`ex_rt` with the
   EX/MEM destination and the MEM/WB destination. Priority is EX/MEM (`2'b10`)
   over MEM/WB (`2'b01`) over the register file (`2'b00`); register `$0` is
   never forwarded. Both ALU operands (`ex_operand_a`, `ex_operand_b`) and the
   store data (`mem_store_data`) are muxed.
2. **Hazard detection unit** (`hazard_detection_unit.v`): asserts `stall` when
   the instruction in EX is a load (`ex_mem_read`) and its destination equals
   `id_rs` or `id_rt` of the instruction in ID. `stall` is suppressed while a
   redirect is active. On a stall the PC and the IF/ID register are frozen and a
   bubble (control signals cleared) is inserted into ID/EX.
3. **Control hazards**: `redirect_valid`/`redirect_pc` are generated in EX for
   taken branches and jumps (including `jr`). On a redirect the IF/ID register is
   flushed and the PC is loaded with `redirect_pc`, so the two wrongly fetched
   instructions never reach ID/EX.
4. **`pipeline_frontend.v`**: exposes `ex_rs` to the backend, instantiates the
   hazard detection unit, and gates PC / IF-ID / ID-EX updates with `stall`.
5. **`pipeline_backend.v`**: instantiates the forwarding unit, adds the operand
   forwarding muxes and the `redirect_pc` path for `jr`.
6. **`mips_pipeline.v`**: wires `ex_rs` from the frontend to the backend.

Instruction semantics, the project opcode map (`shared/cntrlr.v`) and the data
memory organization are unchanged.

## Verification

`verification/prog.asm` sums the positive elements of
`A = {5, -2, 8, -4, 3, 0, -1, 6}` (stored at data addresses 0..28) in a loop,
using `lw`, `slt`, `bne` and `add` with **no NOPs**. It stores the sum at
address 2000 and a done flag at 2004.

- `verification/instructionmemory.txt` — 256 hex words (assembled with
  `mips-assembler`, then opcodes remapped to the project's controller map).
- `verification/datamemory.txt` — 512 binary words, `A` at indices 0..7.
- `verification/tb.v` — runs the pipeline for 400 cycles and prints stall,
  redirect, forwarding and store events.

Expected result: `out1 = 22`, `out2 = 1`, with 8 load-use stalls, 25 forwarding
events and branch/jump redirects observed.

### Directed hazard tests (`verification/Tb_part1_verification.sv`)

A second, self-contained testbench checks each hazard case in isolation. It
builds its own program and data image inside the memory arrays, so it does not
depend on `instructionmemory.txt` / `datamemory.txt` contents (only the files
must exist in the working directory because of `$readmemh/$readmemb`).

| Test | Case | Expected |
|------|------|----------|
| T1 | ALU RAW, distance 1 (EX/MEM forwarding) | 25 |
| T2 | ALU RAW, distance 2 (MEM/WB forwarding) | 200 |
| T3 | load-use, distance 1 (1 stall + forwarding) | 42 |
| T4 | load-use, distance 2 (no stall) | 8 |
| T5 | store data forwarding | 123 |
| T6 | store base forwarding | 77 |
| T7 | branch taken, wrong path flushed | 55 |
| T8 | branch not taken, fall-through executes | 88 |
| T9 | `jal` / `jr` link register + flush | 101 |
| T10 | `$0` never forwarded / written | 10 |

Run with Icarus Verilog (single line, no backslash continuation):

```
iverilog -g2012 -o sim mips_pipeline/forwarding_unit.v mips_pipeline/hazard_detection_unit.v mips_pipeline/pipeline_frontend.v mips_pipeline/pipeline_backend.v mips_pipeline/mips_pipeline.v shared/ELMNTS1.v shared/cntrlr.v verification/tb.v
cd verification
vvp ../sim
```

For the directed testbench replace `verification/tb.v` with
`verification/Tb_part1_verification.sv` and run `vvp ../sim` from
`verification/` as well. With QuestaSim:

```
vlib work
vlog -sv -work work mips_pipeline/forwarding_unit.v mips_pipeline/hazard_detection_unit.v mips_pipeline/pipeline_frontend.v mips_pipeline/pipeline_backend.v mips_pipeline/mips_pipeline.v shared/ELMNTS1.v shared/cntrlr.v verification/Tb_part1_verification.sv
vsim -c -onfinish stop work.Tb_part1_verification -do "run -all; quit -f"
```

Expected output ends with `PART 1 VERIFICATION PASS`.

Note on the ID stage: `pipeline_frontend.v` now bypasses the value being
written back in the same cycle (`wb_write && wb_dest == id_rs/id_rt`) directly
into `id_rs_value` / `id_rt_value`, because the register file write lands on
the clock edge and would otherwise be one cycle late for the instruction in ID.
