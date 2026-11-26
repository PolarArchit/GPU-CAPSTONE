# Windows equivalent of run.sh. Build first with build.ps1 (or CMake directly).
# Everything printed is also saved to data/output/run_log.txt.
$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

$bin = ".\bin\gpu_fft_filter.exe"
if (-not (Test-Path $bin)) { & .\build.ps1 }

if (-not (Get-ChildItem data\input\*.pgm -ErrorAction SilentlyContinue)) {
    python scripts\generate_test_images.py --out data\input --size 512
}

New-Item -ItemType Directory -Force data\output | Out-Null
Remove-Item data\output\*.pgm, data\output\results.csv -ErrorAction SilentlyContinue
$log = "data\output\run_log.txt"

$runs = @(
    @("--selftest"),
    @("--filter", "gaussian-lp", "--cutoff", "0.04"),
    @("--filter", "gaussian-hp", "--cutoff", "0.05"),
    @("--filter", "butterworth-lp", "--cutoff", "0.08", "--order", "4"),
    @("--filter", "bandpass", "--cutoff", "0.02", "--cutoff-high", "0.10"),
    @("--filter", "sharpen", "--cutoff", "0.05", "--alpha", "1", "--beta", "2")
)

& {
    "=== run.ps1 started $(Get-Date) ==="
    nvidia-smi --query-gpu=name,driver_version,memory.total --format=csv
    foreach ($r in $runs) {
        ""
        $extra = if ($r[0] -eq "--selftest") { @() } else { @("--spectrum", "--cpu-check", "--repeat", "20", "--append") }
        & $bin @r @extra
        if ($LASTEXITCODE -ne 0) { throw "gpu_fft_filter failed: $r" }
    }
    "=== run.ps1 finished $(Get-Date) ==="
} 2>&1 | Tee-Object -FilePath $log

python -c "import PIL" 2>$null
if ($LASTEXITCODE -eq 0) {
    python scripts\convert_images.py montage --input data\input --output data\output --out docs\images
}
