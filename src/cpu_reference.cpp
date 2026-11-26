// cpu_reference.cpp - direct 2D DFT filter on the CPU (validation baseline).
#include "cpu_reference.h"

#include <algorithm>
#include <cmath>
#include <complex>

namespace {
using cd = std::complex<double>;
const double kPi = 3.14159265358979323846;

// 1D DFT of `n` samples read from `in` with the given stride, written to `out`
// with the same stride. `tw` holds exp(-2*pi*i*k/n) for k in [0, n).
void dft1d(const cd* in, cd* out, int n, int stride, const std::vector<cd>& tw, bool inverse) {
    for (int k = 0; k < n; ++k) {
        cd acc(0.0, 0.0);
        size_t idx = 0;  // (j * k) mod n, updated incrementally
        for (int j = 0; j < n; ++j) {
            const cd t = inverse ? std::conj(tw[idx]) : tw[idx];
            acc += in[size_t(j) * stride] * t;
            idx += k;
            if (idx >= size_t(n)) idx -= n;
        }
        out[size_t(k) * stride] = acc;
    }
}

std::vector<cd> twiddles(int n) {
    std::vector<cd> tw(n);
    for (int k = 0; k < n; ++k) tw[k] = std::polar(1.0, -2.0 * kPi * k / n);
    return tw;
}

// In-place 2D DFT over a w x h row-major array (rows first, then columns).
void dft2d(std::vector<cd>& a, int w, int h, bool inverse) {
    const auto twW = twiddles(w);
    const auto twH = twiddles(h);
    std::vector<cd> tmp(std::max(w, h));
    for (int y = 0; y < h; ++y) {
        dft1d(&a[size_t(y) * w], tmp.data(), w, 1, twW, inverse);
        std::copy(tmp.begin(), tmp.begin() + w, a.begin() + size_t(y) * w);
    }
    std::vector<cd> col(h);
    for (int x = 0; x < w; ++x) {
        for (int y = 0; y < h; ++y) col[y] = a[size_t(y) * w + x];
        dft1d(col.data(), tmp.data(), h, 1, twH, inverse);
        for (int y = 0; y < h; ++y) a[size_t(y) * w + x] = tmp[y];
    }
}
}  // namespace

std::vector<float> cpuFilterReference(const std::vector<float>& input, int w, int h,
                                      const FilterParams& p) {
    const size_t n = size_t(w) * h;
    std::vector<cd> a(n);
    for (size_t i = 0; i < n; ++i) a[i] = cd(input[i], 0.0);

    dft2d(a, w, h, false);
    for (int v = 0; v < h; ++v)
        for (int u = 0; u < w; ++u) a[size_t(v) * w + u] *= filterGain(radialFrequency(u, v, w, h), p);
    dft2d(a, w, h, true);

    std::vector<float> out(n);
    for (size_t i = 0; i < n; ++i) out[i] = static_cast<float>(a[i].real() / double(n));
    return out;
}
