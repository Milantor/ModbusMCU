# Discovery of the Arm GNU Toolchain (arm-none-eabi) for the firmware build.
#
# Nothing in the repository names a toolchain version or an absolute path. The
# compiler is looked up on PATH or pointed at explicitly:
#   cmake ... -DARM_TOOLCHAIN_ROOT=$HOME/opt/arm-gnu-toolchain-<ver>-x86_64-arm-none-eabi
# Every other path (sysroot, newlib, libgcc, libstdc++ headers) is derived from
# the compiler itself with its -print-* queries. That is what makes the same tree
# build against a different toolchain release without touching CMake code.
#
# Included from the toolchain files, i.e. before project(), so this file defines
# variables only: no targets, no builds.

set(ARM_TOOLCHAIN_ROOT "" CACHE PATH
    "Arm GNU Toolchain root (the directory containing bin/ and arm-none-eabi/)")

# The toolchain file is evaluated a second time inside try_compile, when CMake
# probes the compiler ABI. Cache variables are not inherited by that nested
# project, so the root has to be listed explicitly; without this the lookup runs
# with empty hints and fails on a toolchain that is not on PATH.
list(APPEND CMAKE_TRY_COMPILE_PLATFORM_VARIABLES ARM_TOOLCHAIN_ROOT)

if(ARM_TOOLCHAIN_ROOT)
    set(_arm_hints HINTS "${ARM_TOOLCHAIN_ROOT}/bin")
else()
    set(_arm_hints)
endif()

find_program(ARM_GCC     arm-none-eabi-gcc     ${_arm_hints})
find_program(ARM_GXX     arm-none-eabi-g++     ${_arm_hints})
find_program(ARM_LD      arm-none-eabi-ld      ${_arm_hints})
find_program(ARM_AR      arm-none-eabi-ar      ${_arm_hints})
find_program(ARM_OBJCOPY arm-none-eabi-objcopy ${_arm_hints})
find_program(ARM_SIZE    arm-none-eabi-size    ${_arm_hints})
find_program(ARM_GDB     arm-none-eabi-gdb     ${_arm_hints})

if(NOT ARM_GCC OR NOT ARM_GXX)
    message(FATAL_ERROR
        "arm-none-eabi-gcc was not found.\n"
        "Install the Arm GNU Toolchain (AArch32 bare-metal target) from "
        "https://developer.arm.com/downloads/-/arm-gnu-toolchain-downloads, then "
        "add its bin/ directory to PATH or configure with "
        "-DARM_TOOLCHAIN_ROOT=<toolchain root>.")
endif()

# The queries run with the target flags of this project: the toolchain is
# multi-lib, and libc_nano.a for Cortex-M3 may live in a different directory than
# the one used for the default architecture.
set(_arm_target_flags -mcpu=cortex-m3 -mthumb)

execute_process(COMMAND "${ARM_GCC}" ${_arm_target_flags} -print-sysroot
                OUTPUT_VARIABLE ARM_SYSROOT
                OUTPUT_STRIP_TRAILING_WHITESPACE
                ERROR_QUIET)
if(NOT ARM_SYSROOT)
    # Some builds report an empty sysroot; there the directory next to bin/ is
    # the sysroot.
    get_filename_component(ARM_SYSROOT "${ARM_GCC}" DIRECTORY)
    get_filename_component(ARM_SYSROOT "${ARM_SYSROOT}/../arm-none-eabi" ABSOLUTE)
endif()

execute_process(COMMAND "${ARM_GCC}" ${_arm_target_flags} -print-libgcc-file-name
                OUTPUT_VARIABLE _arm_libgcc
                OUTPUT_STRIP_TRAILING_WHITESPACE)
execute_process(COMMAND "${ARM_GCC}" ${_arm_target_flags} -print-file-name=libc_nano.a
                OUTPUT_VARIABLE _arm_libc_nano
                OUTPUT_STRIP_TRAILING_WHITESPACE)

# -print-file-name answers with the bare file name when the library is absent,
# which is exactly what a toolchain without newlib-nano would do.
if(_arm_libc_nano STREQUAL "libc_nano.a" OR NOT EXISTS "${_arm_libc_nano}")
    message(FATAL_ERROR
        "newlib-nano (libc_nano.a) not found under ${ARM_SYSROOT}. The clang "
        "configuration links -lc_nano explicitly, so a toolchain without nano "
        "libraries cannot be used as is.")
endif()

get_filename_component(ARM_LIBGCC_DIR "${_arm_libgcc}" DIRECTORY)
get_filename_component(ARM_NEWLIB_DIR "${_arm_libc_nano}" DIRECTORY)

# libstdc++ headers are versioned (include/c++/<gcc version>). Globbing instead
# of building the path from the version number keeps the build working across
# toolchain updates.
file(GLOB _arm_cxx_dirs LIST_DIRECTORIES true "${ARM_SYSROOT}/include/c++/*")
if(NOT _arm_cxx_dirs)
    message(FATAL_ERROR "libstdc++ headers not found under ${ARM_SYSROOT}/include/c++")
endif()
list(GET _arm_cxx_dirs 0 ARM_CXX_INCLUDE)

message(STATUS "Arm toolchain: ${ARM_GCC}")
message(STATUS "  sysroot:   ${ARM_SYSROOT}")
message(STATUS "  newlib:    ${ARM_NEWLIB_DIR}")
message(STATUS "  libgcc:    ${ARM_LIBGCC_DIR}")
message(STATUS "  libstdc++: ${ARM_CXX_INCLUDE}")
