# Synthesizes narration.json with a built-in Windows voice (System.Speech),
# one WAV per sentence: presentation\build\audio\sNN_KK.wav
param(
    [string]$Voice = "Microsoft Zira Desktop",  # or "Microsoft David Desktop"
    [int]$Rate = 0                              # -10 (slow) .. 10 (fast)
)
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Speech
$here = $PSScriptRoot
$out = Join-Path $here "build\audio"
New-Item -ItemType Directory -Force $out | Out-Null
Get-ChildItem $out -Filter *.wav | Remove-Item

$slides = Get-Content (Join-Path $here "narration.json") -Raw -Encoding UTF8 | ConvertFrom-Json
$fmt = New-Object System.Speech.AudioFormat.SpeechAudioFormatInfo(
    22050, [System.Speech.AudioFormat.AudioBitsPerSample]::Sixteen,
    [System.Speech.AudioFormat.AudioChannel]::Mono)

$synth = New-Object System.Speech.Synthesis.SpeechSynthesizer
$synth.SelectVoice($Voice)
$synth.Rate = $Rate
for ($i = 0; $i -lt $slides.Count; $i++) {
    $sentences = $slides[$i].sentences
    for ($k = 0; $k -lt $sentences.Count; $k++) {
        $file = Join-Path $out ("s{0:D2}_{1:D2}.wav" -f ($i + 1), ($k + 1))
        $synth.SetOutputToWaveFile($file, $fmt)
        $synth.Speak($sentences[$k])
    }
    Write-Host ("slide {0}: {1} sentences" -f ($i + 1), $sentences.Count)
}
$synth.SetOutputToNull()
$synth.Dispose()
