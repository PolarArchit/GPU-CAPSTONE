# Exports every slide of GPU_FFT_Capstone.pptx to a 1920x1080 PNG using
# PowerPoint (Windows). Output: presentation\build\slides\slide_NN.png
$ErrorActionPreference = "Stop"
$here = $PSScriptRoot
$deck = Join-Path $here "GPU_FFT_Capstone.pptx"
$out = Join-Path $here "build\slides"
New-Item -ItemType Directory -Force $out | Out-Null
Get-ChildItem $out -Filter *.png | Remove-Item

$app = New-Object -ComObject PowerPoint.Application
try {
    # Open(FileName, ReadOnly, Untitled, WithWindow)
    $pres = $app.Presentations.Open($deck, $true, $false, $false)
    foreach ($slide in $pres.Slides) {
        $file = Join-Path $out ("slide_{0:D2}.png" -f $slide.SlideIndex)
        $slide.Export($file, "PNG", 1920, 1080)
        Write-Host "exported $file"
    }
    $pres.Close()
} finally {
    $app.Quit()
    [System.Runtime.InteropServices.Marshal]::ReleaseComObject($app) | Out-Null
}
