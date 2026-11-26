# Makefile for Linux (including the Coursera lab environment).
# On Windows, use CMake instead (see INSTALL).

NVCC      ?= nvcc
# Override for your GPU if needed, e.g. make ARCH="-arch=sm_75"
ARCH      ?=
NVCCFLAGS ?= -O2 -std=c++17 $(ARCH)
LDLIBS    := -lcufft

SRC_DIR := src
BIN_DIR := bin
TARGET  := $(BIN_DIR)/gpu_fft_filter

SOURCES := $(SRC_DIR)/main.cu $(SRC_DIR)/gpu_fft_filter.cu \
           $(SRC_DIR)/cpu_reference.cpp $(SRC_DIR)/pgm_io.cpp
HEADERS := $(wildcard $(SRC_DIR)/*.h $(SRC_DIR)/*.cuh)

.PHONY: all clean run test

all: $(TARGET)

$(TARGET): $(SOURCES) $(HEADERS)
	@mkdir -p $(BIN_DIR)
	$(NVCC) $(NVCCFLAGS) -I$(SRC_DIR) $(SOURCES) -o $@ $(LDLIBS)

test: $(TARGET)
	./$(TARGET) --selftest

run: $(TARGET)
	./run.sh

clean:
	rm -f $(TARGET) $(TARGET).exe
