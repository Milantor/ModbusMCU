# CMake toolchain file: clang 21 producing Cortex-M3 code for STM32F103C8T6.
#
# Usage:
#   cmake -S stm32 -B stm32/build -G Ninja \
#         -DCMAKE_TOOLCHAIN_FILE=stm32/cmake/arm-clang.cmake \
#         [-DARM_TOOLCHAIN_ROOT=$HOME/opt/arm-gnu-toolchain-<ver>-x86_64-arm-none-eabi]
#
# The compiler is a host binary; the ARM target comes from --target. The C/C++
# runtime is taken from the Arm GNU Toolchain, because clang ships no libc and no
# libstdc++ for bare metal, and mixing its headers with newlib would break the ABI.
#
# CMAKE_SYSTEM_NAME Generic is what tells CMake "not the host": without it the
# compiler checks run with host flags and fail on the ARM-only options.

include("${CMAKE_CURRENT_LIST_DIR}/arm-toolchain.cmake")

# Every path below is embedded into a CMAKE_*_FLAGS_INIT string, and ninja passes
# that string to the shell as a single command line: arguments are split on
# whitespace. A toolchain installed under a path with a space cannot be expressed
# this way, so the configure step stops with an explanation instead of the build
# dying later on a truncated "--sysroot=/home/my" argument.
foreach(_arm_path_var IN ITEMS ARM_SYSROOT ARM_CXX_INCLUDE ARM_NEWLIB_DIR
                               ARM_LIBGCC_DIR ARM_LD)
    if("${${_arm_path_var}}" MATCHES "[ ;]")
        message(FATAL_ERROR
            "${_arm_path_var} contains a space or a semicolon: "
            "'${${_arm_path_var}}'. Toolchain paths travel through "
            "CMAKE_*_FLAGS_INIT, which the shell splits on whitespace. Install "
            "the Arm GNU Toolchain into a path without spaces and configure again.")
    endif()
endforeach()

set(CMAKE_SYSTEM_NAME Generic)
set(CMAKE_SYSTEM_PROCESSOR arm)

# The compiler is a host binary: it is looked up on PATH like any other host
# tool, and the ARM target comes from --target below. Debian and Ubuntu ship
# versioned names only (clang-21, no plain clang), hence the order; a plain
# `clang` is accepted only from version 21 on, since the code base is C++23 and
# the flags further down are clang 21 flags. -DCLANG=... and -DCLANGXX=...
# override the lookup for unusual installs.
find_program(CLANG   NAMES clang-21 clang)
find_program(CLANGXX NAMES clang++-21 clang++)

if(NOT CLANG OR NOT CLANGXX)
    message(FATAL_ERROR
        "clang 21 was not found. Install it (apt install clang-21) or configure "
        "with -DCLANG=/path/to/clang-21 -DCLANGXX=/path/to/clang++-21.")
endif()

execute_process(COMMAND "${CLANG}" -dumpversion
                OUTPUT_VARIABLE _clang_version
                OUTPUT_STRIP_TRAILING_WHITESPACE
                ERROR_QUIET
                RESULT_VARIABLE _clang_result)
if(NOT _clang_result EQUAL 0)
    message(FATAL_ERROR
        "CLANG points at '${CLANG}', which is not a runnable clang. "
        "Pass -DCLANG=/path/to/clang-21 explicitly.")
endif()

string(REGEX MATCH "^[0-9]+" _clang_major "${_clang_version}")
if(NOT _clang_major OR _clang_major LESS 21)
    message(FATAL_ERROR
        "clang ${_clang_version} at '${CLANG}' is too old: 21 or newer is "
        "required (C++23 and the assembler flags need it).")
endif()

set(CMAKE_C_COMPILER   "${CLANG}")
set(CMAKE_CXX_COMPILER "${CLANGXX}")
set(CMAKE_ASM_COMPILER "${CLANG}")

# binutils come from the Arm toolchain; clang only compiles and drives the link.
set(CMAKE_AR      "${ARM_AR}"      CACHE FILEPATH "")
set(CMAKE_OBJCOPY "${ARM_OBJCOPY}" CACHE FILEPATH "")
set(CMAKE_SIZE    "${ARM_SIZE}"    CACHE FILEPATH "")

# C++23 is fully supported by clang 21, and the standard library is libstdc++ 15
# from the same toolchain. Extensions are off so that only standard C++ reaches
# the code base.
set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_C_STANDARD 17)
set(CMAKE_C_STANDARD_REQUIRED ON)

set(ARM_TARGET  "thumbv7m-none-eabi")
set(ARM_ARCH    "-mcpu=cortex-m3 -mthumb")

set(CLANG_COMMON "--target=${ARM_TARGET} --sysroot=${ARM_SYSROOT} ${ARM_ARCH}")

# -ffreestanding: no hosted assumptions, no builtins.
# -fshort-enums: ABI of newlib and libgcc, which are built with short enums.
set(CMAKE_C_FLAGS_INIT   "${CLANG_COMMON} -ffreestanding -fshort-enums")
set(CMAKE_ASM_FLAGS_INIT "${CLANG_COMMON} -ffreestanding -fshort-enums")

# libstdc++ headers are not discovered by clang on its own: it does not inspect
# GCC installations, and without these two paths <cstdint> comes from the
# compiler's own include directory while the C++ headers are missing entirely.
set(CMAKE_CXX_FLAGS_INIT
    "${CLANG_COMMON} -ffreestanding -fshort-enums \
     -isystem ${ARM_CXX_INCLUDE} -isystem ${ARM_CXX_INCLUDE}/arm-none-eabi")

# -nostdlib/-nostartfiles: no host crt objects and no implicit -lc++/-lgcc_s.
# Libraries are linked explicitly by the project target.
set(CMAKE_EXE_LINKER_FLAGS_INIT
    "${CLANG_COMMON} \
     --ld-path=${ARM_LD} \
     -nostdlib -nostartfiles -fshort-enums \
     -L${ARM_NEWLIB_DIR} -L${ARM_LIBGCC_DIR}")

# Compiler checks must not link a program: there is no startup code and no
# vector table at that point, only an empty translation unit.
set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY)
