# Run Member C stack unit test on Windows without make.
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
Set-Location -LiteralPath $root

$candidates = @(
    (Get-Command iverilog -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source),
    (Join-Path $root "tools\iverilog\bin\iverilog.exe")
) | Where-Object { $_ -and (Test-Path $_) }

$vvpCandidates = @(
    (Get-Command vvp -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source),
    (Join-Path $root "tools\iverilog\bin\vvp.exe")
) | Where-Object { $_ -and (Test-Path $_) }

if (-not $candidates -or -not $vvpCandidates) {
    Write-Error "iverilog/vvp not found. Install from https://bleyer.org/icarus/ or place binaries under tools/iverilog/bin/"
}

$iverilog = $candidates | Select-Object -First 1
$vvp = $vvpCandidates | Select-Object -First 1

New-Item -ItemType Directory -Force -Path (Join-Path $root "build") | Out-Null
$out = Join-Path $root "build\tb_stack.vvp"

& $iverilog -Wall -Irtl -o $out `
    (Join-Path $root "tb\tb_stack.v") `
    (Join-Path $root "rtl\hardware_stack.v") `
    (Join-Path $root "rtl\ex_wb_register.v") `
    (Join-Path $root "rtl\wb_stage.v")

if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& $vvp $out
exit $LASTEXITCODE
