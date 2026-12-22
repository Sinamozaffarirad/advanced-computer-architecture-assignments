[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
foreach ($tool in 'vlib', 'vlog', 'vsim') {
    Get-Command $tool -ErrorAction Stop | Out-Null
}

$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../..')).Path
$sources = @(
    'mips_single_cycle/ELMNTS1.v'
    'mips_single_cycle/cntrlr.v'
    'mips_single_cycle/datapath.v'
    'mips_single_cycle/mips.v'
    'mips_pipeline/pipeline_frontend.v'
    'mips_pipeline/pipeline_backend.v'
    'mips_pipeline/mips_pipeline.v'
    'mips_pipeline/verification/Tb_pipeline_verification.sv'
) | ForEach-Object { Join-Path $root $_ }

$tempRoot = (Get-Item -LiteralPath ([System.IO.Path]::GetTempPath())).FullName
$scratch = Join-Path $tempRoot ('aca-part2-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $scratch | Out-Null
Push-Location -LiteralPath $scratch
try {
    # The single-cycle core rewrites its data image at startup.
    # Both images and the simulator library live in this scratch directory.
    Set-Content -LiteralPath instructionmemory.txt -Encoding ascii -Value (@('00000000') * 256)
    Set-Content -LiteralPath datamemory.txt -Encoding ascii -Value (@(('0' * 32)) * 512)

    & vlib work
    if ($LASTEXITCODE -ne 0) { throw 'QuestaSim library creation failed.' }
    & vlog -sv -work work @sources
    if ($LASTEXITCODE -ne 0) { throw 'QuestaSim compilation failed.' }

    $passed = $false
    & vsim -c -onfinish stop work.Tb_pipeline_verification `
        -do 'run -all; quit -f' | ForEach-Object {
        if ($_ -match '^# PART 2 VERIFICATION PASS$') { $passed = $true }
        $_
    }
    if ($LASTEXITCODE -ne 0 -or -not $passed) { throw 'Part 2 verification failed.' }
} finally {
    Pop-Location
    $resolved = Get-Item -LiteralPath $scratch
    if ($resolved.Parent.FullName -eq $tempRoot -and $resolved.Name -like 'aca-part2-*') {
        Remove-Item -LiteralPath $resolved.FullName -Recurse -Force
    }
}
