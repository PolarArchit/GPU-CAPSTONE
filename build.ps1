# Windows build: compiles with nvcc inside a Visual Studio x64 developer
# environment. The executable is written to bin\gpu_fft_filter.exe.
#
# This calls nvcc directly rather than going through CMake's Visual Studio
# generator, so it also works when the CUDA Visual Studio integration is not
# installed. (CMakeLists.txt is still provided: cmake -G Ninja ... works too.)
param([string]$Arch = "native")
$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
if (-not (Test-Path $vswhere)) { throw "Visual Studio (with C++ tools) is required: vswhere.exe not found" }
$vs = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (-not $vs) { throw "No Visual Studio installation with C++ x64 tools found" }
$vcvars = Join-Path $vs "VC\Auxiliary\Build\vcvars64.bat"

New-Item -ItemType Directory -Force bin | Out-Null
$sources = "src\main.cu src\gpu_fft_filter.cu src\cpu_reference.cpp src\pgm_io.cpp"
$cmd = "`"$vcvars`" >nul && nvcc -O2 -std=c++17 -arch=$Arch -Xcompiler /EHsc,/W3 -Isrc $sources -o bin\gpu_fft_filter.exe -lcufft"
Write-Host "Building with $vs"
cmd /c $cmd
if ($LASTEXITCODE -ne 0) { throw "Build failed" }
Remove-Item bin\*.exp, bin\*.lib -ErrorAction SilentlyContinue
Write-Host "Built bin\gpu_fft_filter.exe"
