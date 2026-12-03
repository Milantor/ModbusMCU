# CMake toolchain file: GCC 9.2.1 producing Cortex-M3 code for STM32F103C8T6.
#
# Usage:
#   cmake -S stm32 -B stm32/build-gcc -G Ninja \
#         -DCMAKE_TOOLCHAIN_FILE=stm32/cmake/arm-gcc.cmake
#
# This is the fallback configuration. It exists so that a broken clang build can
# be told apart from a broken board: if the GCC build also fails to blink, the
# problem is in the code or in the hardware, not in the compiler.
#
# Unlike clang, this toolchain links its own crt objects, so the _init/_fini
# stubs in src/arch/runtime.cpp are excluded from the GCC build (CMakeLists.txt).

include("${CMAKE_CURRENT_LIST_DIR}/pio-packages.cmake")

set(CMAKE_SYSTEM_NAME Generic)
set(CMAKE_SYSTEM_PROCESSOR arm)

set(CMAKE_C_COMPILER   "${PIO_GCC9_BIN}/arm-none-eabi-gcc")
set(CMAKE_CXX_COMPILER "${PIO_GCC9_BIN}/arm-none-eabi-g++")
set(CMAKE_ASM_COMPILER "${PIO_GCC9_BIN}/arm-none-eabi-gcc")

set(CMAKE_AR      "${PIO_GCC9_BIN}/arm-none-eabi-ar"      CACHE FILEPATH "")
set(CMAKE_OBJCOPY "${PIO_GCC9_BIN}/arm-none-eabi-objcopy" CACHE FILEPATH "")
set(CMAKE_SIZE    "${PIO_GCC9_BIN}/arm-none-eabi-size"    CACHE FILEPATH "")

# GCC 9.2.1 has no -std=c++20/-std=c++23; the spelling is gnu++2a. Extensions
# stay on because that is the only way to get this mode from the standard
# variable, and C++20 support in GCC 9 is partial: concepts and <span> are not
# there, inline variables and nested namespaces are.
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS ON)
set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)

set(ARM_ARCH "-mcpu=cortex-m3 -mthumb")

set(CMAKE_C_FLAGS_INIT   "${ARM_ARCH} -fshort-enums")
set(CMAKE_ASM_FLAGS_INIT "${ARM_ARCH} -fshort-enums")
set(CMAKE_CXX_FLAGS_INIT "${ARM_ARCH} -fshort-enums")

# nano.specs: link against newlib-nano instead of the full newlib.
# nosys.specs: stub system calls so that newlib links without an OS.
set(CMAKE_EXE_LINKER_FLAGS_INIT "${ARM_ARCH} -fshort-enums -specs=nano.specs -specs=nosys.specs")

# Compiler checks must not link a program: there is no startup code and no
# vector table at that point, only an empty translation unit.
set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY)
