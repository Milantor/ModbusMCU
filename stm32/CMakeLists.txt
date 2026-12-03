cmake_minimum_required(VERSION 3.20)

# Firmware for STM32F103C8T6 (Blue Pill), bare metal, no HAL.
#
# Configure with one of the toolchain files in cmake/. The toolchain path must be
# absolute: relative paths are resolved against the build directory, not the
# source directory. Ninja is not on PATH, it comes from the PlatformIO package.
#   cmake -S stm32 -B stm32/build -G Ninja \
#         -DCMAKE_MAKE_PROGRAM=$HOME/.platformio/packages/tool-ninja/ninja \
#         -DCMAKE_TOOLCHAIN_FILE=$PWD/stm32/cmake/arm-clang.cmake
#   cmake -S stm32 -B stm32/build-gcc -G Ninja \
#         -DCMAKE_MAKE_PROGRAM=$HOME/.platformio/packages/tool-ninja/ninja \
#         -DCMAKE_TOOLCHAIN_FILE=$PWD/stm32/cmake/arm-gcc.cmake
# Build:
#   cmake --build stm32/build
# Output: firmware.elf, firmware.bin and firmware.map in the build directory.
# Flash (needs OpenOCD with the st-link driver and an ST-Link attached):
#   cmake --build stm32/build --target flash

project(stm32_bluepill LANGUAGES C CXX ASM)

include("${CMAKE_CURRENT_LIST_DIR}/cmake/pio-packages.cmake")

# compile_commands.json in the build directory: clangd reads the build flags and
# stops guessing includes and the target triple.
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

# The linker script names no suffix, and the target is not a host program:
# the .elf suffix is what the upload and debug steps expect.
set(CMAKE_EXECUTABLE_SUFFIX ".elf")

set(FIRMWARE_SOURCES
    src/main.cpp
    src/arch/delay.cpp
    src/drv/f1/gpio.cpp
    "${PIO_CMSIS_TEMPLATES}/system_stm32f1xx.c"
    "${PIO_CMSIS_TEMPLATES}/gcc/startup_stm32f103xb.S"
)

# clang links with -nostdlib, so _init and _fini must come from the project
# (src/arch/runtime.cpp). GCC links crti.o/crtn.o, which already define both
# symbols, and the same file would produce "multiple definition of _init".
if(CMAKE_CXX_COMPILER_ID STREQUAL "Clang")
    list(APPEND FIRMWARE_SOURCES src/arch/runtime.cpp)
endif()

add_executable(firmware ${FIRMWARE_SOURCES})

target_compile_definitions(firmware PRIVATE STM32F103xB)

target_include_directories(firmware PRIVATE
    src
    "${PIO_CMSIS_CORE}"
    "${PIO_CMSIS_DEVICE}"
)

target_compile_options(firmware PRIVATE
    -Wall -Wextra -Werror
    -Os                      # 64 KB of flash: size, not speed, is the constraint
    -ffunction-sections
    -fdata-sections
    # Debug information for the ST-Link session. It stays in the .elf and never
    # reaches the .bin, so flash usage does not change. DWARF 4 is requested on
    # purpose: gdb 9.2.1 from the toolchain package cannot read DWARF 5, which is
    # what clang 21 emits by default.
    -g -gdwarf-4
)

# C++-only flags. build_flags-style lists would send them to the C compiler too,
# and GCC answers "valid for C++/ObjC++ but not for C"; under -Werror that is an
# error on the CMSIS system_stm32f1xx.c.
target_compile_options(firmware PRIVATE
    $<$<COMPILE_LANGUAGE:CXX>:-fno-exceptions>
    $<$<COMPILE_LANGUAGE:CXX>:-fno-rtti>
    $<$<COMPILE_LANGUAGE:CXX>:-fno-threadsafe-statics>
    $<$<COMPILE_LANGUAGE:CXX>:-fno-use-cxa-atexit>
)

target_link_options(firmware PRIVATE
    -T${PIO_LDSCRIPT}
    -Wl,--gc-sections
    -Wl,-Map=${CMAKE_CURRENT_BINARY_DIR}/firmware.map
)

# clang does not link any C library on its own (-nostdlib in the toolchain file):
# libc_nano, libgcc and the stubs are named explicitly. libc_nano and libgcc
# reference each other, so they go into a group; libc_nano appears twice for the
# __aeabi_* symbols that newlib takes from libgcc.
if(CMAKE_CXX_COMPILER_ID STREQUAL "Clang")
    target_link_libraries(firmware PRIVATE
        -Wl,--start-group c_nano nosys m gcc c_nano -Wl,--end-group)
endif()

add_custom_command(TARGET firmware POST_BUILD
    COMMAND "${CMAKE_OBJCOPY}" -O binary
            $<TARGET_FILE:firmware> "${CMAKE_CURRENT_BINARY_DIR}/firmware.bin"
    COMMENT "Generating firmware.bin"
)

add_custom_target(size
    COMMAND "${CMAKE_SIZE}" -A -d $<TARGET_FILE:firmware>
    COMMAND "${CMAKE_SIZE}" -B -d $<TARGET_FILE:firmware>
    DEPENDS firmware
    COMMENT "Firmware size"
)

# Flashing goes through OpenOCD and an ST-Link. The binary is not vendored: it is
# looked up on PATH, and -DOPENOCD_EXECUTABLE=/path/to/openocd overrides the
# lookup for unusual installs (Homebrew, ~/opt, cross-distro). The target is only
# created when the binary exists, so a machine without OpenOCD can still
# configure and build; only flashing is unavailable there.
find_program(OPENOCD_EXECUTABLE openocd
    DOC "OpenOCD executable used by the flash target")

if(OPENOCD_EXECUTABLE)
    add_custom_target(flash
        COMMAND "${OPENOCD_EXECUTABLE}"
                -f "${CMAKE_CURRENT_LIST_DIR}/openocd/bluepill_f103c8.cfg"
                -c "program $<TARGET_FILE:firmware> verify reset exit"
        DEPENDS firmware
        # openocd reports progress on the console; without this ninja captures
        # the output and prints it only after the command has finished.
        USES_TERMINAL
        COMMENT "Flashing $<TARGET_FILE:firmware> via ST-Link"
    )
else()
    message(STATUS "openocd not found: 'flash' target disabled "
                   "(apt install openocd, or -DOPENOCD_EXECUTABLE=...)")
endif()
