# Presentation outline (5–10 minutes)

A suggested structure for the demo video. Record your screen while you talk
through each part.

1. **Intro (1 min)**
   - What the project does: frequency-domain image filtering on the GPU
   - Why use the frequency domain: any filter costs the same, two FFTs plus a
     multiply, instead of `O(N²K²)` convolution

2. **Architecture (2 min)**. Walk through `src/gpu_fft_filter.cu`.
   - cuFFT R2C/C2R plans, created once per image size and reused
   - `applyFilterKernel`: one thread per half-spectrum bin, with the `1/(w·h)`
     normalisation folded in
   - `logSpectrumKernel`: rebuilding the full spectrum from the half-spectrum via
     conjugate symmetry
   - Thrust for min/max/mean and the weighted spectral-energy reduction
   - Filter math shared between host and device in `filters.cuh`

3. **Live demo (2–3 min)**
   - `bin/gpu_fft_filter --selftest`
   - `run.sh` / `run.ps1`: show the console table
   - Open `docs/images/*_montage.png`: denoising, zone-plate pass-bands, stripe
     removal, edges
   - Optional: convert a SIPI photograph and filter it live

4. **Results (1–2 min)**
   - Accuracy: max error about 4e-4 against the CPU DFT
   - Timing breakdown from `results.csv`: the FFT takes ~0.1 ms; transfers and
     reductions dominate
   - Be clear that the CPU baseline is a naive DFT, not FFTW

5. **Lessons and next steps (1 min)**
   - Handling the Hermitian half-spectrum, cuFFT's normalisation, where the
     bottleneck is
   - Next: streams + pinned memory, `cufftPlanMany` batching, colour images
