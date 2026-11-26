// main.cu - command-line driver: batch frequency-domain filtering of images.
//
//   gpu_fft_filter --input data/input --output data/output --filter gaussian-lp
//                  --cutoff 0.05 --spectrum --cpu-check
//
// Run with --help for all options.

#include <cuda_runtime.h>

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <random>
#include <stdexcept>
#include <string>
#include <vector>

#include "cpu_reference.h"
#include "gpu_fft_filter.cuh"
#include "pgm_io.h"

namespace fs = std::filesystem;

struct Options {
    std::string input = "data/input";
    std::string output = "data/output";
    std::string log;  // defaults to <output>/results.csv
    FilterParams filter;
    bool spectrum = false;
    bool cpuCheck = false;
    bool append = false;
    bool selftest = false;
    int repeat = 1;
};

static void printUsage() {
    std::cout <<
        R"(GPU frequency-domain image filter (cuFFT + Thrust)

Usage: gpu_fft_filter [options]

  --input PATH        PGM file or directory of .pgm files   (default data/input)
  --output DIR        directory for results                  (default data/output)
  --filter NAME       none | gaussian-lp | gaussian-hp | butterworth-lp |
                      butterworth-hp | bandpass | sharpen    (default gaussian-lp)
  --cutoff F          cutoff frequency in cycles/pixel       (default 0.05)
  --cutoff-high F     upper cutoff for bandpass              (default 0.15)
  --order N           Butterworth order                      (default 2)
  --alpha F           sharpen: weight of original            (default 1.0)
  --beta F            sharpen: weight of high-pass detail    (default 1.5)
  --spectrum          also write centred log-magnitude spectra
  --cpu-check         validate against a CPU DFT and report speed-up
  --repeat N          time N runs per image and report the mean (default 1)
  --log FILE          CSV results file          (default <output>/results.csv)
  --append            append to the CSV instead of overwriting it
  --selftest          run built-in correctness tests and exit
  --help              show this message
)";
}

static Options parseArgs(int argc, char** argv) {
    Options o;
    auto need = [&](int& i) -> std::string {
        if (i + 1 >= argc) throw std::runtime_error(std::string("Missing value for ") + argv[i]);
        return argv[++i];
    };
    for (int i = 1; i < argc; ++i) {
        const std::string a = argv[i];
        if (a == "--help" || a == "-h") {
            printUsage();
            std::exit(0);
        } else if (a == "--input") o.input = need(i);
        else if (a == "--output") o.output = need(i);
        else if (a == "--log") o.log = need(i);
        else if (a == "--filter") {
            const std::string name = need(i);
            if (!parseFilterType(name, o.filter.type))
                throw std::runtime_error("Unknown filter '" + name + "'");
        } else if (a == "--cutoff") o.filter.cutoff = std::stof(need(i));
        else if (a == "--cutoff-high") o.filter.cutoffHigh = std::stof(need(i));
        else if (a == "--order") o.filter.order = std::stoi(need(i));
        else if (a == "--alpha") o.filter.alpha = std::stof(need(i));
        else if (a == "--beta") o.filter.beta = std::stof(need(i));
        else if (a == "--repeat") o.repeat = std::max(1, std::stoi(need(i)));
        else if (a == "--spectrum") o.spectrum = true;
        else if (a == "--cpu-check") o.cpuCheck = true;
        else if (a == "--append") o.append = true;
        else if (a == "--selftest") o.selftest = true;
        else throw std::runtime_error("Unknown option '" + a + "' (see --help)");
    }
    if (o.filter.cutoff <= 0) throw std::runtime_error("--cutoff must be > 0");
    if (o.filter.type == FilterType::Bandpass && o.filter.cutoffHigh <= o.filter.cutoff)
        throw std::runtime_error("--cutoff-high must be greater than --cutoff for bandpass");
    if (o.log.empty()) o.log = (fs::path(o.output) / "results.csv").string();
    return o;
}

static std::vector<fs::path> collectInputs(const std::string& input) {
    std::vector<fs::path> files;
    const fs::path p(input);
    if (fs::is_regular_file(p)) {
        files.push_back(p);
    } else if (fs::is_directory(p)) {
        for (const auto& e : fs::directory_iterator(p)) {
            std::string ext = e.path().extension().string();
            std::transform(ext.begin(), ext.end(), ext.begin(), ::tolower);
            if (e.is_regular_file() && ext == ".pgm") files.push_back(e.path());
        }
        std::sort(files.begin(), files.end());
    } else {
        throw std::runtime_error("Input path not found: " + input);
    }
    return files;
}

static float maxAbsDiff(const std::vector<float>& a, const std::vector<float>& b) {
    float m = 0;
    for (size_t i = 0; i < a.size(); ++i) m = std::max(m, std::fabs(a[i] - b[i]));
    return m;
}

static void printDevice() {
    int dev = 0;
    cudaDeviceProp prop{};
    if (cudaGetDevice(&dev) != cudaSuccess || cudaGetDeviceProperties(&prop, dev) != cudaSuccess)
        throw std::runtime_error("No CUDA-capable device found");
    int rt = 0;
    cudaRuntimeGetVersion(&rt);
    std::printf("GPU: %s (compute %d.%d, %d SMs, %.1f GB), CUDA runtime %d.%d\n", prop.name,
                prop.major, prop.minor, prop.multiProcessorCount,
                prop.totalGlobalMem / (1024.0 * 1024.0 * 1024.0), rt / 1000, (rt % 1000) / 10);
}

// ---------------------------------------------------------------------------
// Self test: correctness checks that need no input files.
// ---------------------------------------------------------------------------
static int runSelfTest() {
    std::printf("Running self tests...\n");
    GpuFftFilter gpu;
    std::mt19937 rng(42);
    std::uniform_real_distribution<float> dist(0.0f, 255.0f);
    int failures = 0;

    struct Case {
        int w, h;
        FilterType type;
        float tol;
    };
    // Odd and even sizes exercise both Hermitian-symmetry edge cases.
    const Case cases[] = {
        {256, 256, FilterType::None, 1e-2f},
        {201, 133, FilterType::None, 1e-2f},
        {128, 96, FilterType::GaussianLowpass, 1e-2f},
        {97, 64, FilterType::ButterworthHighpass, 1e-2f},
        {120, 75, FilterType::Bandpass, 1e-2f},
        {64, 64, FilterType::Sharpen, 1e-2f},
    };
    for (const auto& c : cases) {
        std::vector<float> img(size_t(c.w) * c.h);
        for (auto& v : img) v = dist(rng);
        FilterParams p;
        p.type = c.type;
        p.cutoff = 0.08f;
        p.cutoffHigh = 0.2f;
        FilterResult r;
        gpu.run(img, c.w, c.h, p, filterNeedsNormalization(p.type), false, r);
        const std::vector<float> ref =
            (c.type == FilterType::None) ? img : cpuFilterReference(img, c.w, c.h, p);
        const float err = maxAbsDiff(r.raw, ref);
        bool ok = err < c.tol;
        if (c.type == FilterType::None) ok = ok && std::fabs(r.stats.energyRetained - 1.0) < 1e-4;
        std::printf("  %-15s %4dx%-4d max|gpu-ref| = %.2e  energy = %.4f  %s\n",
                    filterName(c.type), c.w, c.h, err, r.stats.energyRetained,
                    ok ? "PASS" : "FAIL");
        if (!ok) ++failures;
    }
    std::printf(failures ? "%d self test(s) FAILED\n" : "All self tests passed\n", failures);
    return failures ? 1 : 0;
}

// ---------------------------------------------------------------------------
// Batch processing
// ---------------------------------------------------------------------------
static int runBatch(const Options& o) {
    const auto files = collectInputs(o.input);
    if (files.empty()) {
        std::cerr << "No .pgm files found in " << o.input
                  << " (generate some with scripts/generate_test_images.py)\n";
        return 1;
    }
    fs::create_directories(o.output);
    if (fs::path(o.log).has_parent_path()) fs::create_directories(fs::path(o.log).parent_path());

    const bool writeHeader = !o.append || !fs::exists(o.log) || fs::file_size(o.log) == 0;
    std::ofstream csv(o.log, o.append ? std::ios::app : std::ios::trunc);
    if (!csv) throw std::runtime_error("Cannot open log file " + o.log);
    if (writeHeader) {
        csv << "image,width,height,filter,cutoff,cutoff_high,order,repeat,"
               "h2d_ms,fft_ms,filter_ms,ifft_ms,post_ms,d2h_ms,analysis_ms,total_ms,"
               "megapixels_per_s,in_mean,out_mean,out_min,out_max,energy_retained,"
               "cpu_ms,speedup,max_abs_err_vs_cpu\n";
    }

    const FilterParams& p = o.filter;
    const bool normalize = filterNeedsNormalization(p.type);
    std::printf("Filter: %s  cutoff=%.4f", filterName(p.type), p.cutoff);
    if (p.type == FilterType::Bandpass) std::printf("  cutoff_high=%.4f", p.cutoffHigh);
    if (p.type == FilterType::ButterworthLowpass || p.type == FilterType::ButterworthHighpass)
        std::printf("  order=%d", p.order);
    if (p.type == FilterType::Sharpen) std::printf("  alpha=%.2f beta=%.2f", p.alpha, p.beta);
    std::printf("\nImages: %zu  ->  %s\n\n", files.size(), o.output.c_str());
    std::printf("%-28s %10s %9s %9s %10s %9s %10s\n", "image", "size", "fft ms", "total ms",
                "MPix/s", "energy", "cpu check");

    GpuFftFilter gpu;
    int lastW = -1, lastH = -1;
    for (const auto& file : files) {
        GrayImage img = readPgm(file.string());
        const std::string stem = file.stem().string();

        // Untimed warm-up whenever the size changes, so plan creation and lazy
        // module loading do not distort the steady-state timings.
        FilterResult r;
        if (img.width != lastW || img.height != lastH) {
            gpu.run(img.pixels, img.width, img.height, p, normalize, false, r);
            lastW = img.width;
            lastH = img.height;
        }

        StageTimings sum;
        for (int k = 0; k < o.repeat; ++k) {
            gpu.run(img.pixels, img.width, img.height, p, normalize, o.spectrum && k == 0, r);
            sum.h2d += r.t.h2d;
            sum.fft += r.t.fft;
            sum.filter += r.t.filter;
            sum.ifft += r.t.ifft;
            sum.post += r.t.post;
            sum.d2h += r.t.d2h;
            sum.analysis += r.t.analysis;
            sum.total += r.t.total;
        }
        if (o.repeat > 1) {
            // `r` holds the last run's images; spectra came from the first run.
            FilterResult first;
            gpu.run(img.pixels, img.width, img.height, p, normalize, o.spectrum, first);
            r.specIn = std::move(first.specIn);
            r.specOut = std::move(first.specOut);
        }
        const float n = static_cast<float>(o.repeat);
        StageTimings t{sum.h2d / n, sum.fft / n, sum.filter / n, sum.ifft / n,
                       sum.post / n, sum.d2h / n, sum.analysis / n, sum.total / n};

        const std::string tag = filterName(p.type);
        writePgm((fs::path(o.output) / (stem + "_" + tag + ".pgm")).string(), img.width,
                 img.height, r.image);
        if (o.spectrum) {
            writePgm((fs::path(o.output) / (stem + "_spectrum.pgm")).string(), img.width,
                     img.height, r.specIn);
            writePgm((fs::path(o.output) / (stem + "_" + tag + "_spectrum.pgm")).string(),
                     img.width, img.height, r.specOut);
        }

        double cpuMs = -1, speedup = -1;
        float cpuErr = -1;
        std::string cpuNote = "-";
        if (o.cpuCheck) {
            if (size_t(img.width) * img.height > size_t(1024) * 1024) {
                cpuNote = "skipped";
            } else {
                const auto t0 = std::chrono::steady_clock::now();
                const auto ref = cpuFilterReference(img.pixels, img.width, img.height, p);
                const auto t1 = std::chrono::steady_clock::now();
                cpuMs = std::chrono::duration<double, std::milli>(t1 - t0).count();
                cpuErr = maxAbsDiff(r.raw, ref);
                const double gpuMs = t.total - t.analysis;
                speedup = gpuMs > 0 ? cpuMs / gpuMs : -1;
                char buf[64];
                std::snprintf(buf, sizeof buf, "err %.1e %s", cpuErr, cpuErr < 1e-2f ? "OK" : "BAD");
                cpuNote = buf;
            }
        }

        const double pipelineMs = t.total - t.analysis;
        const double mpix = pipelineMs > 0 ? (img.width * double(img.height) / 1e6) / (pipelineMs / 1e3) : 0;
        char size[32];
        std::snprintf(size, sizeof size, "%dx%d", img.width, img.height);
        std::printf("%-28s %10s %9.3f %9.3f %10.1f %9.4f %10s\n", stem.c_str(), size,
                    t.fft + t.ifft, pipelineMs, mpix, r.stats.energyRetained, cpuNote.c_str());

        csv << stem << ',' << img.width << ',' << img.height << ',' << tag << ',' << p.cutoff << ','
            << p.cutoffHigh << ',' << p.order << ',' << o.repeat << ',' << t.h2d << ',' << t.fft
            << ',' << t.filter << ',' << t.ifft << ',' << t.post << ',' << t.d2h << ','
            << t.analysis << ',' << t.total << ',' << mpix << ',' << r.stats.inMean << ','
            << r.stats.outMean << ',' << r.stats.outMin << ',' << r.stats.outMax << ','
            << r.stats.energyRetained << ',' << cpuMs << ',' << speedup << ',' << cpuErr << '\n';
    }
    std::printf("\nWrote results to %s\n", o.log.c_str());
    std::printf("(times exclude the diagnostic spectrum/energy step; see analysis_ms in the CSV)\n");
    return 0;
}

int main(int argc, char** argv) {
    try {
        const Options o = parseArgs(argc, argv);
        printDevice();
        return o.selftest ? runSelfTest() : runBatch(o);
    } catch (const std::exception& e) {
        std::cerr << "Error: " << e.what() << "\n";
        return 1;
    }
}
