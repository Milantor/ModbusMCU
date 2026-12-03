# Paths to the toolchain components taken from PlatformIO packages.
#
# PlatformIO is no longer the build system, but it already downloaded the
# toolchains, the CMSIS sources and the linker scripts into a stable location.
# Reusing them keeps the build reproducible without downloading anything new and
# without vendoring gigabytes into the repository. All such paths live here and
# nowhere else: a package version bump is a one-file change.
#
# The package directory can be overridden on the command line:
#   cmake ... -DPIO_PACKAGES=/some/other/.platformio/packages

set(PIO_PACKAGES "$ENV{HOME}/.platformio/packages" CACHE PATH
    "PlatformIO packages directory")

# ---------------------------------------------------------------------------
# GCC 9.2.1. Used twice, for two different reasons:
#   - as the compiler of the GCC configuration (compilers + runtime, one package);
#   - as the C/C++ runtime for clang, which ships no libc/libstdc++ for bare metal.
# Library layout is thumb/v7-m/nofp: Cortex-M3, no FPU.
# ---------------------------------------------------------------------------
set(PIO_GCC9_ROOT    "${PIO_PACKAGES}/toolchain-gccarmnoneeabi")
set(PIO_GCC9_BIN     "${PIO_GCC9_ROOT}/bin")
set(PIO_GCC9_SYSROOT "${PIO_GCC9_ROOT}/arm-none-eabi")
set(PIO_CXX_INCLUDE  "${PIO_GCC9_SYSROOT}/include/c++/9.2.1")
set(PIO_NEWLIB_DIR   "${PIO_GCC9_SYSROOT}/lib/thumb/v7-m/nofp")
set(PIO_LIBGCC_DIR   "${PIO_GCC9_ROOT}/lib/gcc/arm-none-eabi/9.2.1/thumb/v7-m/nofp")

# ---------------------------------------------------------------------------
# CMSIS: core headers, device headers, startup file and the clock setup source.
# ---------------------------------------------------------------------------
set(PIO_CMSIS_CORE      "${PIO_PACKAGES}/framework-cmsis/CMSIS/Include")
set(PIO_CMSIS_DEVICE    "${PIO_PACKAGES}/framework-cmsis-stm32f1/Include")
set(PIO_CMSIS_TEMPLATES "${PIO_PACKAGES}/framework-cmsis-stm32f1/Source/Templates")

# ---------------------------------------------------------------------------
# Linker script: 64 KB flash, 20 KB RAM, stack at the top of RAM.
# ---------------------------------------------------------------------------
set(PIO_LDSCRIPT "${PIO_PACKAGES}/tool-ldscripts-ststm32/stm32f1/STM32F103C8TX_FLASH.ld")
