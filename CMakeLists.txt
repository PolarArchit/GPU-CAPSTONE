cmake_minimum_required(VERSION 3.24)
project(gpu_fft_filter LANGUAGES CXX CUDA)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CUDA_STANDARD 17)
set(CMAKE_CUDA_STANDARD_REQUIRED ON)

# Build for the GPU in this machine unless an architecture list is given,
# e.g. -DCMAKE_CUDA_ARCHITECTURES="75;86;89".
if(NOT DEFINED CMAKE_CUDA_ARCHITECTURES)
  set(CMAKE_CUDA_ARCHITECTURES native)
endif()

if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
  set(CMAKE_BUILD_TYPE Release)
endif()

find_package(CUDAToolkit REQUIRED)

add_executable(gpu_fft_filter
  src/main.cu
  src/gpu_fft_filter.cu
  src/cpu_reference.cpp
  src/pgm_io.cpp
)
target_include_directories(gpu_fft_filter PRIVATE src)
target_link_libraries(gpu_fft_filter PRIVATE CUDA::cudart CUDA::cufft)

# Put the executable in bin/ (the $<1:...> stops Visual Studio adding bin/Release).
set_target_properties(gpu_fft_filter PROPERTIES
  RUNTIME_OUTPUT_DIRECTORY $<1:${CMAKE_SOURCE_DIR}/bin>)

if(MSVC)
  target_compile_options(gpu_fft_filter PRIVATE $<$<COMPILE_LANGUAGE:CXX>:/W3 /O2>)
else()
  target_compile_options(gpu_fft_filter PRIVATE $<$<COMPILE_LANGUAGE:CXX>:-Wall -O2>)
endif()
