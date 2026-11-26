#!/usr/bin/env bash
# Build (if needed), run the self tests, then filter every image in data/input
# with each demo filter. Everything printed is also saved to data/output/run_log.txt.
set -euo pipefail
cd "$(dirname "$0")"

BIN=./bin/gpu_fft_filter
[ -x "$BIN" ] || [ -x "$BIN.exe" ] || make
[ -x "$BIN" ] || BIN="$BIN.exe"

PY=$(command -v python3 || command -v python)
if ! ls data/input/*.pgm >/dev/null 2>&1; then
    "$PY" scripts/generate_test_images.py --out data/input --size 512
fi

mkdir -p data/output
rm -f data/output/*.pgm data/output/results.csv
LOG=data/output/run_log.txt

{
    echo "=== run.sh started $(date) ==="
    nvidia-smi --query-gpu=name,driver_version,memory.total --format=csv || true
    echo
    "$BIN" --selftest
    echo
    "$BIN" --filter gaussian-lp    --cutoff 0.04               --spectrum --cpu-check --repeat 20 --append
    echo
    "$BIN" --filter gaussian-hp    --cutoff 0.05               --spectrum --cpu-check --repeat 20 --append
    echo
    "$BIN" --filter butterworth-lp --cutoff 0.08 --order 4     --spectrum --cpu-check --repeat 20 --append
    echo
    "$BIN" --filter bandpass       --cutoff 0.02 --cutoff-high 0.10 --spectrum --cpu-check --repeat 20 --append
    echo
    "$BIN" --filter sharpen        --cutoff 0.05 --alpha 1 --beta 2 --spectrum --cpu-check --repeat 20 --append
    echo "=== run.sh finished $(date) ==="
} 2>&1 | tee "$LOG"

# Optional: PNG figures for the README (needs Pillow).
if "$PY" -c "import PIL" 2>/dev/null; then
    "$PY" scripts/convert_images.py montage --input data/input --output data/output --out docs/images
fi
