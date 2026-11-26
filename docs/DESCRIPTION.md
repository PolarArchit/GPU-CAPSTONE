# Short description (for the Coursera submission form)

I built a GPU tool that filters batches of grayscale images in the frequency
domain using CUDA libraries from this course. Each image is transformed with a
cuFFT real-to-complex 2D FFT. A custom CUDA kernel multiplies the half-spectrum
by one of seven filter transfer functions: Gaussian and Butterworth
low-/high-pass, band-pass, high-frequency-emphasis sharpening, and an all-pass
filter for testing. A cuFFT complex-to-real transform then brings the image
back, and Thrust reductions (minmax_element, reduce, transform_reduce)
normalise the result and compute statistics. The tool can also render centred
log-magnitude spectra before and after filtering. It reports the fraction of
spectral energy each filter keeps, with correct weighting for the Hermitian
half-spectrum.

Every GPU result is checked against an independent double-precision CPU DFT.
The largest error across all runs was 4e-4 grey levels. A self-test mode covers
odd, even and non-power-of-two sizes. Each pipeline stage is timed with CUDA
events and logged to CSV. On an RTX 4060 Laptop GPU, a 512×512 image goes
through the whole pipeline in about 0.8 ms, and the two FFTs take only about
0.1 ms. So at this size, memory transfers and reductions are the bottleneck.

Proof of execution is in the repository: data/output/run_log.txt (console log),
data/output/results.csv (per-image timings and accuracy), the filtered images
and spectra in data/output/, and comparison figures in docs/images/.
