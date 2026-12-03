# CMake toolchain file: clang 21 producing Cortex-M3 code for STM32F103C8T6.
#
# Usage:
#   cmake -S stm32 -B stm32/build -G Ninja \
#         -DCMAKE_TOOLCHAIN_FILE=stm32/cmake/arm-clang.cmake
#
# The compiler is a host binary; the ARM target comes from --target. The C/C++
# runtime is taken from the GCC 9.2.1 package: clang has no libc and no libstdc++
# for bare metal, and mixing its own headers with newlib would break the ABI.
#
# CMAKE_SYSTEM_NAME Generic is what tells CMake "not the host": without it the
# compiler checks run with host flags and fail on the ARM-only options.

include("${CMAKE_CURRENT_LIST_DIR}/pio-packages.cmake")

set(CMAKE_SYSTEM_NAME Generic)
set(CMAKE_SYSTEM_PROCESSOR arm)

set(CLANG   "/usr/bin/clang-21"   CACHE FILEPATH "clang binary")
set(CLANGXX "/usr/bin/clang++-21" CACHE FILEPATH "clang++ binary")

set(CMAKE_C_COMPILER   "${CLANG}")
set(CMAKE_CXX_COMPILER "${CLANGXX}")
set(CMAKE_ASM_COMPILER "${CLANG}")

# binutils and the C/C++ libraries come from the GCC package; clang only compiles.
set(CMAKE_AR      "${PIO_GCC9_BIN}/arm-none-eabi-ar"      CACHE FILEPATH "")
set(CMAKE_OBJCOPY "${PIO_GCC9_BIN}/arm-none-eabi-objcopy" CACHE FILEPATH "")
set(CMAKE_SIZE    "${PIO_GCC9_BIN}/arm-none-eabi-size"    CACHE FILEPATH "")

# C++23 is fully supported by clang 21, but the standard library is libstdc++
# 9.2.1: <span>, <expected>, <format> and <ranges> are absent. Extensions are
# off so that only standard C++ reaches the code base.
set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_C_STANDARD 17)
set(CMAKE_C_STANDARD_REQUIRED ON)

set(ARM_TARGET  "thumbv7m-none-eabi")
set(ARM_ARCH    "-mcpu=cortex-m3 -mthumb")

set(CLANG_COMMON "--target=${ARM_TARGET} --sysroot=${PIO_GCC9_SYSROOT} ${ARM_ARCH}")

# -ffreestanding: no hosted assumptions, no builtins.
# -fshort-enums: ABI of newlib and libgcc, which were built with short enums.
set(CMAKE_C_FLAGS_INIT   "${CLANG_COMMON} -ffreestanding -fshort-enums")
set(CMAKE_ASM_FLAGS_INIT "${CLANG_COMMON} -ffreestanding -fshort-enums")

# libstdc++ headers are not discovered by clang on its own: it does not inspect
# GCC installations, and without these two paths <cstdint> comes from the
# compiler's own include directory while the C++ headers are missing entirely.
set(CMAKE_CXX_FLAGS_INIT
    "${CLANG_COMMON} -ffreestanding -fshort-enums \
     -isystem ${PIO_CXX_INCLUDE} -isystem ${PIO_CXX_INCLUDE}/arm-none-eabi")

# -nostdlib/-nostartfiles: no host crt objects and no implicit -lc++/-lgcc_s.
# Libraries are linked explicitly by the project target.
set(CMAKE_EXE_LINKER_FLAGS_INIT
    "${CLANG_COMMON} \
     --ld-path=${PIO_GCC9_BIN}/arm-none-eabi-ld \
     -nostdlib -nostartfiles -fshort-enums \
     -L${PIO_NEWLIB_DIR} -L${PIO_LIBGCC_DIR}")

# Compiler checks must not link a program: there is no startup code and no
# vector table at that point, only an empty translation unit.
set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY)
