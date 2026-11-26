# GPU Frequency-Domain Image Filtering with cuFFT and Thrust

Capstone project for the Coursera **GPU Programming Specialization**
(course: *CUDA Advanced Libraries*).

## Overview

This project filters batches of grayscale images in the **frequency domain** on an
NVIDIA GPU. Each image is transformed with **cuFFT**, multiplied by a filter
transfer function `H(u, v)` in a custom CUDA kernel, transformed back, and
post-processed with **Thrust** reductions. The same program also renders the
image's Fourier spectrum before and after filtering, measures how much spectral
energy the filter kept, and checks every GPU result against an independent
CPU implementation.

Seven filters are available:

| filter           | `H(d)` at radial frequency `d` (cycles/pixel) | typical use            |
|------------------|-----------------------------------------------|------------------------|
| `gaussian-lp`    | `exp(-d²/2c²)`                                 | denoising / smoothing  |
| `gaussian-hp`    | `1 - exp(-d²/2c²)`                             | edges / fine detail    |
| `butterworth-lp` | `1 / (1 + (d/c)^2n)`                           | sharper cut-off        |
| `butterworth-hp` | `1 / (1 + (c/d)^2n)`                           | sharper edge detection |
| `bandpass`       | `exp(-d²/2c_h²) - exp(-d²/2c²)`                | keep a range of scales |
| `sharpen`        | `α + β·(1 - exp(-d²/2c²))`                     | high-frequency boost   |
| `none`           | `1`                                            | round-trip self test   |

### Why the frequency domain?

Convolving an `N×N` image with a `K×K` kernel costs `O(N²K²)`. In the frequency
domain, any filter, however wide, costs two FFTs plus one point-wise multiply:
`O(N² log N)`. That makes wide or custom-shaped filters cheap, and the FFT is
something GPUs (and cuFFT) are very good at.

## GPU pipeline

```
 host image ──H2D──▶ cufftExecR2C ──▶ applyFilterKernel ──▶ cufftExecC2R ──▶ Thrust min/max/mean ──▶ toU8Kernel ──D2H──▶ PGM
                          │                    │
                          └─ logSpectrumKernel + Thrust (spectrum images, spectral energy)
```

| step                   | CUDA library / feature                                                             |
|------------------------|------------------------------------------------------------------------------------|
| forward / inverse FFT  | cuFFT real-to-complex and complex-to-real 2D plans (reused across same-size images) |
| filter multiply        | custom 2D-grid kernel over the Hermitian half-spectrum (`h × (w/2+1)`)             |
| spectrum visualisation | custom kernel that rebuilds the full centred spectrum through conjugate symmetry   |
| statistics             | `thrust::minmax_element`, `thrust::reduce`, `thrust::transform_reduce`             |
| spectral energy        | `thrust::transform_reduce` over a counting iterator, with weights for symmetric bins |
| timing                 | CUDA events around every stage                                                     |

## Code organization

```
bin/        built executable (created by make / build.ps1, not committed)
data/
  input/    input images (.pgm); synthetic ones come from scripts/generate_test_images.py
  output/   filtered images, spectra, results.csv and run_log.txt (proof of execution)
docs/
  images/   PNG comparison montages used in this README
  PRESENTATION.md  outline for the 5–10 minute demo video
lib/        (empty: the only dependencies are the CUDA toolkit and cuFFT)
scripts/
  generate_test_images.py  synthetic test images, pure Python
  convert_images.py        TIFF/PNG/JPEG → PGM, PGM → PNG, comparison montages (Pillow)
src/
  main.cu             command-line interface, batch loop, CSV logging, self tests
  gpu_fft_filter.cu   cuFFT plans, CUDA kernels, Thrust reductions, event timing
  gpu_fft_filter.cuh
  filters.cuh         filter transfer functions (__host__ __device__, shared with CPU)
  cpu_reference.cpp   direct 2D DFT on the CPU: validation and baseline
  pgm_io.cpp          PGM reader/writer
CMakeLists.txt  CMake build (Linux, or Windows with Ninja)
Makefile        Linux / Coursera lab build
build.ps1       Windows build (nvcc + MSVC)
run.sh          Linux: build, self-test, run every demo filter, make figures
run.ps1         Windows equivalent of run.sh
INSTALL         installation instructions
```

## Building and running

See [INSTALL](INSTALL) for prerequisites. In short:

```bash
# Linux / Coursera lab
make
./run.sh
```

```powershell
# Windows (Visual Studio 2022 + CUDA Toolkit)
.\build.ps1
.\run.ps1
```

Manual use:

```bash
./bin/gpu_fft_filter --selftest
./bin/gpu_fft_filter --input data/input --output data/output \
    --filter gaussian-lp --cutoff 0.04 --spectrum --cpu-check --repeat 20
./bin/gpu_fft_filter --help
```

### Using real photographs

The program reads PGM files. To use images from the
[USC SIPI database](https://sipi.usc.edu/database/database.php) or any other
TIFF/PNG/JPEG source:

```bash
pip install pillow
python scripts/convert_images.py to-pgm path/to/images/*.tiff --out data/input
```

### Outputs

For each input `name.pgm` and filter `F`, the program writes:

* `data/output/name_F.pgm`: the filtered image
* `data/output/name_spectrum.pgm`: the centred log-magnitude spectrum of the input (`--spectrum`)
* `data/output/name_F_spectrum.pgm`: the spectrum after filtering (`--spectrum`)
* one row per image in `data/output/results.csv`: per-stage timings, throughput,
  image statistics, retained spectral energy, CPU time and the max error against the CPU

`run.sh` / `run.ps1` also save the full console output to `data/output/run_log.txt`
and build the comparison montages in `docs/images/`.

## Results

Measured on an **NVIDIA GeForce RTX 4060 Laptop GPU** (compute 8.9, 24 SMs, 8 GB),
CUDA 12.8, Windows 11. Times are the mean of 20 runs after a warm-up run.
"Pipeline" is everything from the host-to-device copy to the device-to-host copy;
the optional spectrum/energy diagnostics are timed separately (`analysis_ms`).

### Correctness

`--selftest` (odd and even sizes, every filter family) and `--cpu-check` (every
image × every filter in `run.sh`) compare the GPU output against a
double-precision CPU DFT. The largest difference across all 20 image/filter runs
was **4.1 × 10⁻⁴ grey levels** (on a 0–255 scale). That is float32 rounding.
The all-pass filter keeps exactly 100% of the spectral energy, which confirms the
energy computation and the normalisation.

### Performance (gaussian-lp, cutoff 0.04)

| image        | size    | FFT + IFFT (ms) | pipeline (ms) | throughput (MPix/s) | energy kept |
|--------------|---------|-----------------|---------------|---------------------|-------------|
| checkerboard | 384×293 | 0.114           | 0.563         | 200                 | 85.6%       |
| noisy_shapes | 512×512 | 0.107           | 0.914         | 287                 | 89.7%       |
| stripes      | 512×512 | 0.152           | 1.001         | 262                 | 95.7%       |
| zone_plate   | 512×512 | 0.104           | 0.816         | 321                 | 66.8%       |

What the numbers show:

* The two FFTs take only **~0.1 ms** for a 512×512 image; most of the pipeline
  time goes to PCIe transfers (~0.15 ms in, ~0.28 ms out, because both the float
  result and the 8-bit image are copied back) and to the Thrust reductions.
  For larger batches, the next step would be pinned memory with CUDA streams to
  overlap transfers with compute, or batched `cufftPlanMany` transforms.
* The CPU reference is a **direct, unoptimised O(N³) DFT** (about 0.7 s per
  512×512 image). It exists to give an independent correctness check, so the
  roughly 800× ratio in `results.csv` (`speedup` column) is against that naive
  baseline, **not** against an optimised CPU FFT library such as FFTW.
* The non-power-of-two 384×293 image runs through cuFFT's mixed-radix path
  correctly, with errors equally small.

### Visual results

Each row: input, input spectrum, then the output of each filter.

**Denoising.** The low-pass filters remove the Gaussian noise. High-pass and
band-pass keep only the edges.
![noisy shapes](docs/images/noisy_shapes_montage.png)

**Zone plate.** Every spatial frequency appears in one image, so each filter's
pass-band is directly visible. The spectrum also shows aliasing from the
image's corners, which go past the Nyquist frequency.
![zone plate](docs/images/zone_plate_montage.png)

**Periodic interference.** A fine diagonal stripe pattern sits on top of a
smooth scene. The low-pass filters remove the stripes completely, while the
high-pass and band-pass filters keep almost only the stripes. The lines through
the spectrum are leakage: the stripe frequency is not a whole number of cycles
across the image.
![stripes](docs/images/stripes_montage.png)

**Two scales.** The low-pass filters blur the fine 16-pixel checkerboard much
more than the 64-pixel squares. The band-pass filter (0.02–0.10 cycles/pixel)
keeps the fine pattern but reduces the large squares to their edges.
![checkerboard](docs/images/checkerboard_montage.png)

## Lessons learned

* cuFFT's R2C transform stores only `w/2+1` columns. Visualising the full
  spectrum and computing its total energy both need the conjugate-symmetry
  relation `F(u, v) = conj(F(-u, -v))`, including the special first and
  Nyquist columns when the width is even.
* cuFFT's inverse transform is unnormalised. The `1/(w·h)` factor is folded into
  the filter multiply, which avoids an extra pass over the data.
* At these image sizes the FFT is not the bottleneck. Memory transfers and
  reductions are, so data movement is what to optimise next.
* Writing the filter math once as `__host__ __device__` functions made it
  straightforward to build a CPU reference that agrees with the GPU to ~1e-4.

## Possible extensions

* Batched transforms (`cufftPlanMany`) and CUDA streams with pinned memory for
  large image sets
* Colour images (filter each channel, or work in YCbCr)
* Notch filters that automatically find and remove periodic-noise peaks
* An optimised CPU baseline (FFTW) for a fair speed-up comparison
