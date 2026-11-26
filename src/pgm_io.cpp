// pgm_io.cpp - minimal reader/writer for PGM (portable graymap) images.
#include "pgm_io.h"

#include <cctype>
#include <filesystem>
#include <fstream>
#include <stdexcept>

namespace {
// On Windows, paths longer than MAX_PATH (260) need the \\?\ prefix unless the
// executable opts in to long paths, so add it when a path gets close.
std::filesystem::path osPath(const std::string& path) {
    std::filesystem::path p(path);
#ifdef _WIN32
    const std::wstring abs = std::filesystem::absolute(p).lexically_normal().wstring();
    if (abs.size() >= 240 && abs.rfind(L"\\\\?\\", 0) != 0) return std::filesystem::path(L"\\\\?\\" + abs);
#endif
    return p;
}

// Reads the next header token, skipping whitespace and '#' comments.
std::string nextToken(std::istream& in) {
    std::string tok;
    int c;
    while ((c = in.get()) != EOF) {
        if (c == '#') {
            while ((c = in.get()) != EOF && c != '\n') {
            }
        } else if (!std::isspace(c)) {
            tok.push_back(static_cast<char>(c));
            break;
        }
    }
    while ((c = in.peek()) != EOF && !std::isspace(c) && c != '#') {
        tok.push_back(static_cast<char>(in.get()));
    }
    return tok;
}

int nextInt(std::istream& in, const std::string& path) {
    const std::string tok = nextToken(in);
    try {
        return std::stoi(tok);
    } catch (...) {
        throw std::runtime_error("Malformed PGM header in " + path);
    }
}
}  // namespace

GrayImage readPgm(const std::string& path) {
    std::ifstream in(osPath(path), std::ios::binary);
    if (!in) throw std::runtime_error("Cannot open " + path);

    const std::string magic = nextToken(in);
    if (magic != "P5" && magic != "P2")
        throw std::runtime_error(path + " is not a PGM file (magic '" + magic + "')");

    GrayImage img;
    img.width = nextInt(in, path);
    img.height = nextInt(in, path);
    const int maxval = nextInt(in, path);
    if (img.width <= 0 || img.height <= 0 || maxval <= 0 || maxval > 65535)
        throw std::runtime_error("Invalid PGM dimensions or maxval in " + path);

    const size_t n = size_t(img.width) * img.height;
    img.pixels.resize(n);
    const float scale = 255.0f / maxval;

    if (magic == "P2") {
        for (size_t i = 0; i < n; ++i) img.pixels[i] = nextInt(in, path) * scale;
        return img;
    }

    in.get();  // single whitespace byte after maxval
    if (maxval < 256) {
        std::vector<unsigned char> buf(n);
        if (!in.read(reinterpret_cast<char*>(buf.data()), n))
            throw std::runtime_error("Truncated pixel data in " + path);
        for (size_t i = 0; i < n; ++i) img.pixels[i] = buf[i] * scale;
    } else {
        std::vector<unsigned char> buf(2 * n);  // 16-bit samples are big-endian
        if (!in.read(reinterpret_cast<char*>(buf.data()), 2 * n))
            throw std::runtime_error("Truncated pixel data in " + path);
        for (size_t i = 0; i < n; ++i) img.pixels[i] = ((buf[2 * i] << 8) | buf[2 * i + 1]) * scale;
    }
    return img;
}

void writePgm(const std::string& path, int width, int height,
              const std::vector<unsigned char>& pixels) {
    std::ofstream out(osPath(path), std::ios::binary);
    if (!out) throw std::runtime_error("Cannot write " + path);
    out << "P5\n" << width << " " << height << "\n255\n";
    out.write(reinterpret_cast<const char*>(pixels.data()), pixels.size());
    if (!out) throw std::runtime_error("Failed writing " + path);
}
