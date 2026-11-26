// filters.cuh - frequency-domain filter definitions shared by host and device.
#pragma once

#include <cmath>
#include <string>

#ifdef __CUDACC__
#define HD __host__ __device__
#else
#define HD
#endif

enum class FilterType : int {
    None = 0,            // all-pass (used for the round-trip self test)
    GaussianLowpass,     // smooth / denoise
    GaussianHighpass,    // edges / fine detail
    ButterworthLowpass,  // sharper roll-off than Gaussian
    ButterworthHighpass,
    Bandpass,            // difference of two Gaussian low-pass filters
    Sharpen              // high-frequency emphasis: alpha + beta * highpass
};

// Plain-old-data so it can be passed by value to a CUDA kernel.
struct FilterParams {
    FilterType type = FilterType::GaussianLowpass;
    float cutoff = 0.05f;      // cycles/pixel, 0 < cutoff <= ~0.7
    float cutoffHigh = 0.15f;  // upper cutoff for the band-pass filter
    int order = 2;             // Butterworth order
    float alpha = 1.0f;        // sharpen: weight of the original image
    float beta = 1.5f;         // sharpen: weight of the high-pass component
};

// Gain H(d) of the filter at normalized radial frequency d (cycles/pixel).
HD inline float filterGain(float d, const FilterParams& p) {
    const float c = p.cutoff;
    switch (p.type) {
        case FilterType::None:
            return 1.0f;
        case FilterType::GaussianLowpass:
            return expf(-(d * d) / (2.0f * c * c));
        case FilterType::GaussianHighpass:
            return 1.0f - expf(-(d * d) / (2.0f * c * c));
        case FilterType::ButterworthLowpass:
            return 1.0f / (1.0f + powf(d / c, 2.0f * p.order));
        case FilterType::ButterworthHighpass:
            return d == 0.0f ? 0.0f : 1.0f / (1.0f + powf(c / d, 2.0f * p.order));
        case FilterType::Bandpass: {
            const float ch = p.cutoffHigh;
            return expf(-(d * d) / (2.0f * ch * ch)) - expf(-(d * d) / (2.0f * c * c));
        }
        case FilterType::Sharpen:
            return p.alpha + p.beta * (1.0f - expf(-(d * d) / (2.0f * c * c)));
    }
    return 1.0f;
}

// Radial frequency of DFT bin (u, v) for a w x h image, with wrap-around so
// that bins in the upper half map to negative frequencies.
HD inline float radialFrequency(int u, int v, int w, int h) {
    const float fu = (u <= w / 2 ? u : u - w) / static_cast<float>(w);
    const float fv = (v <= h / 2 ? v : v - h) / static_cast<float>(h);
    return sqrtf(fu * fu + fv * fv);
}

bool parseFilterType(const std::string& name, FilterType& out);
const char* filterName(FilterType t);
// Filters whose output is centred on zero are min-max normalized for display;
// the others are clamped to [0, 255].
bool filterNeedsNormalization(FilterType t);
