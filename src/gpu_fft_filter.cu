// gpu_fft_filter.cu - frequency-domain image filtering on the GPU.
//
// Pipeline for one image:
//   host -> device copy
//   cuFFT R2C forward transform            (cufftExecR2C)
//   [diagnostics] centred log spectrum + spectral energy (custom kernel + Thrust)
//   multiply spectrum by filter H(u, v)     (custom kernel)
//   cuFFT C2R inverse transform             (cufftExecC2R)
//   min / max / mean of the result          (Thrust)
//   quantize to 8 bit                       (custom kernel)
//   device -> host copy

#include "gpu_fft_filter.cuh"

#include <thrust/device_ptr.h>
#include <thrust/execution_policy.h>
#include <thrust/extrema.h>
#include <thrust/functional.h>
#include <thrust/iterator/counting_iterator.h>
#include <thrust/reduce.h>
#include <thrust/transform_reduce.h>

#include <cstdio>
#include <cstdlib>
#include <stdexcept>
#include <string>

#define CUDA_CHECK(call)                                                          \
    do {                                                                          \
        cudaError_t err_ = (call);                                                \
        if (err_ != cudaSuccess) {                                                \
            throw std::runtime_error(std::string("CUDA error: ") +               \
                                     cudaGetErrorString(err_) + " at " +         \
                                     __FILE__ + ":" + std::to_string(__LINE__)); \
        }                                                                         \
    } while (0)

#define CUFFT_CHECK(call)                                                         \
    do {                                                                          \
        cufftResult r_ = (call);                                                  \
        if (r_ != CUFFT_SUCCESS) {                                                \
            throw std::runtime_error("cuFFT error " + std::to_string(r_) +       \
                                     " at " + __FILE__ + ":" +                    \
                                     std::to_string(__LINE__));                   \
        }                                                                         \
    } while (0)

// ---------------------------------------------------------------------------
// Filter name helpers
// ---------------------------------------------------------------------------
namespace {
struct NamedFilter {
    const char* name;
    FilterType type;
};
const NamedFilter kFilters[] = {
    {"none", FilterType::None},
    {"gaussian-lp", FilterType::GaussianLowpass},
    {"gaussian-hp", FilterType::GaussianHighpass},
    {"butterworth-lp", FilterType::ButterworthLowpass},
    {"butterworth-hp", FilterType::ButterworthHighpass},
    {"bandpass", FilterType::Bandpass},
    {"sharpen", FilterType::Sharpen},
};
}  // namespace

bool parseFilterType(const std::string& name, FilterType& out) {
    for (const auto& f : kFilters) {
        if (name == f.name) {
            out = f.type;
            return true;
        }
    }
    return false;
}

const char* filterName(FilterType t) {
    for (const auto& f : kFilters)
        if (f.type == t) return f.name;
    return "unknown";
}

bool filterNeedsNormalization(FilterType t) {
    return t == FilterType::GaussianHighpass || t == FilterType::ButterworthHighpass ||
           t == FilterType::Bandpass;
}

// ---------------------------------------------------------------------------
// Kernels
// ---------------------------------------------------------------------------

// Multiplies the half-spectrum (h rows x wc = w/2+1 columns) by H(u, v) and by
// `scale` (1 / (w*h)), which undoes cuFFT's unnormalized inverse transform.
__global__ void applyFilterKernel(cufftComplex* F, int w, int h, int wc, FilterParams p,
                                  float scale) {
    const int u = blockIdx.x * blockDim.x + threadIdx.x;
    const int v = blockIdx.y * blockDim.y + threadIdx.y;
    if (u >= wc || v >= h) return;
    const float g = filterGain(radialFrequency(u, v, w, h), p) * scale;
    cufftComplex& c = F[v * wc + u];
    c.x *= g;
    c.y *= g;
}

// Builds a centred (DC in the middle) log-magnitude spectrum of the full
// w x h image from the Hermitian half-spectrum produced by the R2C transform.
__global__ void logSpectrumKernel(const cufftComplex* F, float* out, int w, int h, int wc) {
    const int x = blockIdx.x * blockDim.x + threadIdx.x;
    const int y = blockIdx.y * blockDim.y + threadIdx.y;
    if (x >= w || y >= h) return;
    int u = ((x - w / 2) % w + w) % w;
    int v = ((y - h / 2) % h + h) % h;
    if (u >= wc) {  // use conjugate symmetry: F(u, v) = conj(F(-u, -v))
        u = (w - u) % w;
        v = (h - v) % h;
    }
    const cufftComplex c = F[v * wc + u];
    out[y * w + x] = log1pf(sqrtf(c.x * c.x + c.y * c.y));
}

// Converts floats to 8 bit, either by min-max normalization or by clamping.
__global__ void toU8Kernel(const float* in, unsigned char* out, int n, bool normalize,
                           float lo, float hi) {
    const int i = blockIdx.x * blockDim.x + threadIdx.x;
    if (i >= n) return;
    float v = in[i];
    if (normalize) v = (hi > lo) ? (v - lo) * 255.0f / (hi - lo) : 0.0f;
    v = fminf(fmaxf(v, 0.0f), 255.0f);
    out[i] = static_cast<unsigned char>(v + 0.5f);
}

// Power of a half-spectrum bin, weighted by how many full-spectrum bins it
// stands for (interior columns appear twice through conjugate symmetry).
struct WeightedPower {
    const cufftComplex* F;
    int w, wc;
    __device__ double operator()(int i) const {
        const int u = i % wc;
        const bool single = (u == 0) || ((w % 2 == 0) && (u == wc - 1));
        const cufftComplex c = F[i];
        return (single ? 1.0 : 2.0) * (double(c.x) * c.x + double(c.y) * c.y);
    }
};

// ---------------------------------------------------------------------------
// GpuFftFilter
// ---------------------------------------------------------------------------
namespace {
double spectralEnergy(const cufftComplex* dF, int w, int h, int wc) {
    const int n = h * wc;
    return thrust::transform_reduce(thrust::device, thrust::counting_iterator<int>(0),
                                    thrust::counting_iterator<int>(n),
                                    WeightedPower{dF, w, wc}, 0.0, thrust::plus<double>());
}

void minMaxMean(const float* d, int n, float& lo, float& hi, float& mean) {
    thrust::device_ptr<const float> p(d);
    auto mm = thrust::minmax_element(thrust::device, p, p + n);
    lo = *mm.first;
    hi = *mm.second;
    mean = static_cast<float>(
        thrust::reduce(thrust::device, p, p + n, 0.0, thrust::plus<double>()) / n);
}

class EventTimer {
public:
    EventTimer() {
        for (auto& e : ev_) CUDA_CHECK(cudaEventCreate(&e));
    }
    ~EventTimer() {
        for (auto& e : ev_) cudaEventDestroy(e);
    }
    void mark(int i) { CUDA_CHECK(cudaEventRecord(ev_[i])); }
    float ms(int a, int b) {
        CUDA_CHECK(cudaEventSynchronize(ev_[b]));
        float t = 0;
        CUDA_CHECK(cudaEventElapsedTime(&t, ev_[a], ev_[b]));
        return t;
    }

private:
    cudaEvent_t ev_[10];
};
}  // namespace

GpuFftFilter::~GpuFftFilter() { release(); }

void GpuFftFilter::release() {
    if (havePlans_) {
        cufftDestroy(planFwd_);
        cufftDestroy(planInv_);
        havePlans_ = false;
    }
    cudaFree(dIn_);
    cudaFree(dOut_);
    cudaFree(dSpec_);
    cudaFree(dU8_);
    cudaFree(dFreq_);
    dIn_ = dOut_ = dSpec_ = nullptr;
    dU8_ = nullptr;
    dFreq_ = nullptr;
    w_ = h_ = 0;
}

void GpuFftFilter::ensureSize(int w, int h) {
    if (w == w_ && h == h_) return;
    release();
    const size_t n = size_t(w) * h;
    const size_t nc = size_t(w / 2 + 1) * h;
    CUDA_CHECK(cudaMalloc(&dIn_, n * sizeof(float)));
    CUDA_CHECK(cudaMalloc(&dOut_, n * sizeof(float)));
    CUDA_CHECK(cudaMalloc(&dSpec_, n * sizeof(float)));
    CUDA_CHECK(cudaMalloc(&dU8_, n));
    CUDA_CHECK(cudaMalloc(&dFreq_, nc * sizeof(cufftComplex)));
    // cufftPlan2d takes (rows, cols): rows are the slowest-varying dimension.
    CUFFT_CHECK(cufftPlan2d(&planFwd_, h, w, CUFFT_R2C));
    CUFFT_CHECK(cufftPlan2d(&planInv_, h, w, CUFFT_C2R));
    havePlans_ = true;
    w_ = w;
    h_ = h;
}

void GpuFftFilter::run(const std::vector<float>& input, int w, int h, const FilterParams& p,
                       bool normalizeOutput, bool computeSpectra, FilterResult& r) {
    ensureSize(w, h);
    const int n = w * h;
    const int wc = w / 2 + 1;
    const dim3 block(16, 16);
    const dim3 gridHalf((wc + 15) / 16, (h + 15) / 16);
    const dim3 gridFull((w + 15) / 16, (h + 15) / 16);
    const int threads = 256;
    const int blocks1d = (n + threads - 1) / threads;

    EventTimer tm;
    float tAnalysis = 0;
    tm.mark(0);
    CUDA_CHECK(cudaMemcpy(dIn_, input.data(), n * sizeof(float), cudaMemcpyHostToDevice));
    tm.mark(1);
    CUFFT_CHECK(cufftExecR2C(planFwd_, dIn_, dFreq_));
    tm.mark(2);

    // --- diagnostics on the input spectrum (timed separately) ---
    float inLo, inHi;
    minMaxMean(dIn_, n, inLo, inHi, r.stats.inMean);
    const double energyIn = spectralEnergy(dFreq_, w, h, wc);
    if (computeSpectra) {
        float lo, hi, mean;
        logSpectrumKernel<<<gridFull, block>>>(dFreq_, dSpec_, w, h, wc);
        CUDA_CHECK(cudaGetLastError());
        minMaxMean(dSpec_, n, lo, hi, mean);
        toU8Kernel<<<blocks1d, threads>>>(dSpec_, dU8_, n, true, lo, hi);
        CUDA_CHECK(cudaGetLastError());
        r.specIn.resize(n);
        CUDA_CHECK(cudaMemcpy(r.specIn.data(), dU8_, n, cudaMemcpyDeviceToHost));
    }
    tm.mark(3);
    tAnalysis += tm.ms(2, 3);

    applyFilterKernel<<<gridHalf, block>>>(dFreq_, w, h, wc, p, 1.0f / n);
    CUDA_CHECK(cudaGetLastError());
    tm.mark(4);

    // --- diagnostics on the filtered spectrum ---
    const double scale = 1.0 / n;
    const double energyOut = spectralEnergy(dFreq_, w, h, wc) / (scale * scale);
    r.stats.energyRetained = energyIn > 0 ? energyOut / energyIn : 0.0;
    if (computeSpectra) {
        float lo, hi, mean;
        logSpectrumKernel<<<gridFull, block>>>(dFreq_, dSpec_, w, h, wc);
        CUDA_CHECK(cudaGetLastError());
        minMaxMean(dSpec_, n, lo, hi, mean);
        toU8Kernel<<<blocks1d, threads>>>(dSpec_, dU8_, n, true, lo, hi);
        CUDA_CHECK(cudaGetLastError());
        r.specOut.resize(n);
        CUDA_CHECK(cudaMemcpy(r.specOut.data(), dU8_, n, cudaMemcpyDeviceToHost));
    }
    tm.mark(5);
    tAnalysis += tm.ms(4, 5);

    CUFFT_CHECK(cufftExecC2R(planInv_, dFreq_, dOut_));
    tm.mark(6);
    minMaxMean(dOut_, n, r.stats.outMin, r.stats.outMax, r.stats.outMean);
    toU8Kernel<<<blocks1d, threads>>>(dOut_, dU8_, n, normalizeOutput, r.stats.outMin,
                                      r.stats.outMax);
    CUDA_CHECK(cudaGetLastError());
    tm.mark(7);
    r.raw.resize(n);
    r.image.resize(n);
    CUDA_CHECK(cudaMemcpy(r.raw.data(), dOut_, n * sizeof(float), cudaMemcpyDeviceToHost));
    CUDA_CHECK(cudaMemcpy(r.image.data(), dU8_, n, cudaMemcpyDeviceToHost));
    tm.mark(8);

    r.t.h2d = tm.ms(0, 1);
    r.t.fft = tm.ms(1, 2);
    r.t.filter = tm.ms(3, 4);
    r.t.ifft = tm.ms(5, 6);
    r.t.post = tm.ms(6, 7);
    r.t.d2h = tm.ms(7, 8);
    r.t.analysis = tAnalysis;
    r.t.total = tm.ms(0, 8);
}
