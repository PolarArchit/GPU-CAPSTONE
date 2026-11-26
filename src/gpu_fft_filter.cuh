// gpu_fft_filter.cuh - cuFFT + Thrust frequency-domain filtering pipeline.
#pragma once

#include <cufft.h>
#include <vector>

#include "filters.cuh"

struct StageTimings {  // milliseconds, measured with CUDA events
    float h2d = 0, fft = 0, filter = 0, ifft = 0, post = 0, d2h = 0;
    float analysis = 0;  // spectrum images + energy reductions (diagnostics)
    float total = 0;
};

struct ImageStats {
    float inMean = 0;
    float outMin = 0, outMax = 0, outMean = 0;
    double energyRetained = 0;  // sum |H F|^2 / sum |F|^2 over the full spectrum
};

struct FilterResult {
    std::vector<float> raw;               // filtered image, un-quantized
    std::vector<unsigned char> image;     // filtered image, 8-bit for display
    std::vector<unsigned char> specIn;    // centred log-magnitude spectrum (input)
    std::vector<unsigned char> specOut;   // centred log-magnitude spectrum (filtered)
    StageTimings t;
    ImageStats stats;
};

class GpuFftFilter {
public:
    GpuFftFilter() = default;
    ~GpuFftFilter();
    GpuFftFilter(const GpuFftFilter&) = delete;
    GpuFftFilter& operator=(const GpuFftFilter&) = delete;

    // Filters a w x h single-channel image whose values are in [0, 255].
    // Plans and buffers are reused across calls with the same size.
    void run(const std::vector<float>& input, int w, int h, const FilterParams& p,
             bool normalizeOutput, bool computeSpectra, FilterResult& result);

private:
    void ensureSize(int w, int h);
    void release();

    int w_ = 0, h_ = 0;
    cufftHandle planFwd_ = 0, planInv_ = 0;
    bool havePlans_ = false;
    float* dIn_ = nullptr;
    float* dOut_ = nullptr;
    float* dSpec_ = nullptr;
    unsigned char* dU8_ = nullptr;
    cufftComplex* dFreq_ = nullptr;
};
