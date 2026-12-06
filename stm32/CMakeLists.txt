cmake_minimum_required(VERSION 3.20)

# The repository root is one level up: the firmware is the stm32/ subproject,
# while the CMSIS submodules live in third_party/ at the top of the tree.
get_filename_component(PROJECT_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/.." ABSOLUTE)

# CMSIS comes from git submodules: third_party/cmsis (Arm CMSIS Core) and
# third_party/cmsis_device_f1 (ST device headers, system file, startup code).
# A fresh clone leaves both directories empty, so the initialisation happens
# here: one command less to remember, and a failed download stops the configure
# with a single message instead of a wall of "core_cm3.h: No such file".
find_package(Git QUIET)
foreach(_submodule IN ITEMS third_party/cmsis third_party/cmsis_device_f1)
    if(NOT EXISTS "${PROJECT_ROOT}/${_submodule}/.git")
        if(NOT Git_FOUND)
            message(FATAL_ERROR
                "Submodule ${_submodule} is not initialised and git was not found. "
                "Clone with --recursive or run "
                "'git submodule update --init --recursive' manually.")
        endif()
        message(STATUS "Initialising submodule ${_submodule}")
        execute_process(
            COMMAND "${GIT_EXECUTABLE}" submodule update --init --recursive "${_submodule}"
            WORKING_DIRECTORY "${PROJECT_ROOT}"
            RESULT_VARIABLE _submodule_result)
        if(NOT _submodule_result EQUAL 0)
            message(FATAL_ERROR "git submodule update failed for ${_submodule}")
        endif()
    endif()
endforeach()

set(CMSIS_CORE      "${PROJECT_ROOT}/third_party/cmsis/CMSIS/Core/Include")
set(CMSIS_DEVICE    "${PROJECT_ROOT}/third_party/cmsis_device_f1/Include")
set(CMSIS_TEMPLATES "${PROJECT_ROOT}/third_party/cmsis_device_f1/Source/Templates")
set(LDSCRIPT        "${CMAKE_CURRENT_SOURCE_DIR}/ld/STM32F103C8TX.ld")

# Firmware for STM32F103C8T6 (Blue Pill), bare metal, no HAL.
#
# Configure and build through the presets in CMakePresets.json:
#   cd stm32
#   cmake --preset stm32-clang && cmake --build --preset stm32-clang
#   cmake --preset stm32-gcc   && cmake --build --preset stm32-gcc
# Flash:
#   cmake --build --preset flash
# When a toolchain file is passed by hand, its path must be absolute: relative
# paths are resolved against the build directory, not the source directory.
# Output: firmware.elf, firmware.bin and firmware.map in the build directory.
# Flash (needs OpenOCD with the st-link driver and an ST-Link attached):
#   cmake --build stm32/build --target flash

project(stm32_bluepill LANGUAGES C CXX ASM)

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
    "${CMSIS_TEMPLATES}/system_stm32f1xx.c"
    "${CMSIS_TEMPLATES}/gcc/startup_stm32f103xb.s"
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
    "${CMSIS_CORE}"
    "${CMSIS_DEVICE}"
)

# Language-guarded on purpose: the startup file is assembly. C flags such as
# -ffunction-sections or -fshort-enums mean nothing there, and clang reports them
# as unused command line arguments; with -Werror that aborts the build. The
# assembler gets its own line instead, so -Werror stays unconditional for C/C++.
target_compile_options(firmware PRIVATE
    $<$<COMPILE_LANGUAGE:C,CXX>:-Wall>
    $<$<COMPILE_LANGUAGE:C,CXX>:-Wextra>
    $<$<COMPILE_LANGUAGE:C,CXX>:-Werror>
    $<$<COMPILE_LANGUAGE:C,CXX>:-Os>  # 64 KB of flash: size, not speed, is the constraint
    $<$<COMPILE_LANGUAGE:C,CXX>:-ffunction-sections>
    $<$<COMPILE_LANGUAGE:C,CXX>:-fdata-sections>
    # Debug information for the ST-Link session. It stays in the .elf and never
    # reaches the .bin, so flash usage does not change. DWARF 5 is fine here: gdb
    # 16 from the Arm toolchain reads it, and the DWARF 4 override that the
    # PlatformIO toolchain needed is gone with it.
    $<$<COMPILE_LANGUAGE:C,CXX>:-g>
    # The dependency-file flags CMake passes to the driver are not consumed by the
    # integrated assembler. Silencing them here is narrower than dropping -Werror.
    $<$<COMPILE_LANGUAGE:ASM>:-Wno-unused-command-line-argument>
    $<$<COMPILE_LANGUAGE:ASM>:-g>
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
    -T${LDSCRIPT}
    -Wl,--gc-sections
    # newlib ships objects without a .note.GNU-stack section; binutils 2.4x warns
    # about the implied executable stack. There is no stack execution on Cortex-M,
    # so state it explicitly instead of silencing the warning.
    -Wl,-z,noexecstack
    # binutils 2.4x warns about a LOAD segment with RWX permissions. The image is
    # executed from flash and nothing is ever written there at run time, so the
    # warning has no meaning for this target.
    -Wl,--no-warn-rwx-segments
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
