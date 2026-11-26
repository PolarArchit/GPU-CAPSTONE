// pgm_io.h - minimal reader/writer for PGM (portable graymap) images.
#pragma once

#include <string>
#include <vector>

struct GrayImage {
    int width = 0;
    int height = 0;
    std::vector<float> pixels;  // row-major, values scaled to [0, 255]
};

// Reads binary (P5, 8- or 16-bit) and ASCII (P2) PGM files. Throws on error.
GrayImage readPgm(const std::string& path);

// Writes an 8-bit binary (P5) PGM file. Throws on error.
void writePgm(const std::string& path, int width, int height,
              const std::vector<unsigned char>& pixels);
