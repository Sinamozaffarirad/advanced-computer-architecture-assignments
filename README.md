## Part 2 pipeline verification

With QuestaSim (`vlib`, `vlog`, and `vsim`) on `PATH`, run this command from the assignment root in PowerShell.

```powershell
.\mips_pipeline\verification\verify_pipeline.ps1
```

The runner compiles both cores and executes the directed programs in `Tb_pipeline_verification.sv`. It uses temporary memory images because the single-cycle core rewrites `datamemory.txt` at startup. The run passes when it prints `PART 2 VERIFICATION PASS`.

Five runs check both cores against the same expected architectural state. Six deliberate short-gap runs expect stale register reads in the pipeline. The verifier also checks the pipeline registers at each active clock edge and reports the failing case, cycle, and values on a mismatch.
