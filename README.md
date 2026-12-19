# Advanced Computer Architecture — CA2 (Part 1)

Five-stage pipelined MIPS processor from CA1, prepared as the starting point for
hardware data-hazard handling (forwarding, load-use stall, flush).

## Layout

| Path | Contents |
| --- | --- |
| `mips_pipeline/mips_pipeline.v` | Top level: connects frontend and backend |
| `mips_pipeline/pipeline_frontend.v` | IF + ID stages, IF/ID and ID/EX registers |
| `mips_pipeline/pipeline_backend.v` | EX, MEM, WB stages, EX/MEM and MEM/WB registers |
| `shared/ELMNTS1.v` | Shared RTL: ALU, register file, memories, extenders, muxes |
| `shared/cntrlr.v` | Shared instruction decoder (project opcode map) |

## Notes

- Instruction image: `instructionmemory.txt` (hex, one word per line, 256 words).
- Data image: `datamemory.txt` (binary, 512 words); `out1 = mem_data[500]`, `out2 = mem_data[501]`.
- The pipeline currently assumes software-inserted NOPs; there is no forwarding,
  stall, or flush logic yet.
