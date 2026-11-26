// cpu_reference.h - straightforward CPU implementation of the same filter,
// used to validate the GPU output and as a speed baseline.
#pragma once

#include <vector>

#include "filters.cuh"

// Applies the filter with a direct (row-column, O(N^3)) double-precision DFT.
// Deliberately simple rather than fast: it is an independent check on cuFFT.
std::vector<float> cpuFilterReference(const std::vector<float>& input, int w, int h,
                                      const FilterParams& p);
