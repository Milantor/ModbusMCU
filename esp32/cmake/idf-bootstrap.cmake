# Bootstrap for the ESP32 side of the project.
#
# This repository keeps the same rule as the STM32 tree: CMake fetches what the
# build needs instead of asking the developer to run installers by hand. For
# ESP-IDF that means three steps, each guarded by an existence check so a second
# configure costs nothing:
#
#   1. third_party/esp-idf is cloned at the pinned tag when it is missing.
#      Recursive and shallow: the IDF tree carries its own submodules and a full
#      history is of no use here.
#   2. install.sh esp32 runs when the tools directory is missing. It downloads
#      the xtensa toolchain and creates the Python environment (2-3 GB, once,
#      no root).
#   3. the environment printed by "idf_tools.py export" is applied with
#      set(ENV{...}), because IDF finds its compiler through PATH.
#
# A pre-set IDF_PATH/IDF_TOOLS_PATH wins over everything here: on a machine that
# already has ESP-IDF, or inside the espressif/idf container, nothing is
# downloaded.

set(IDF_VERSION "v5.5.6" CACHE STRING "ESP-IDF release to use")

# Explicit values win, then the environment, then the defaults. The environment
# matters because CI runs inside the espressif/idf image, where IDF_PATH is
# /opt/esp/idf and the tools are already installed; nothing is downloaded there.
if(NOT IDF_PATH AND DEFINED ENV{IDF_PATH})
    set(IDF_PATH "$ENV{IDF_PATH}" CACHE PATH "ESP-IDF checkout")
endif()
if(NOT IDF_TOOLS_PATH AND DEFINED ENV{IDF_TOOLS_PATH})
    set(IDF_TOOLS_PATH "$ENV{IDF_TOOLS_PATH}" CACHE PATH "ESP-IDF tools directory")
endif()

if(NOT IDF_PATH)
    set(IDF_PATH "${CMAKE_CURRENT_LIST_DIR}/../../third_party/esp-idf"
        CACHE PATH "ESP-IDF checkout")
endif()
if(NOT IDF_TOOLS_PATH)
    set(IDF_TOOLS_PATH "$ENV{HOME}/.espressif" CACHE PATH "ESP-IDF tools directory")
endif()

# Both paths must be canonical. idf-env.json (the record install.sh writes into
# the tools directory) is keyed by the normalized IDF path; a path with "../.."
# in it does not match the record, the per-target tool filter is skipped, and
# "idf_tools.py export" then demands the toolchains of every chip.
if(EXISTS "${IDF_PATH}")
    file(REAL_PATH "${IDF_PATH}" _idf_path_real)
    set(IDF_PATH "${_idf_path_real}" CACHE PATH "ESP-IDF checkout" FORCE)
endif()
if(EXISTS "${IDF_TOOLS_PATH}")
    file(REAL_PATH "${IDF_TOOLS_PATH}" _idf_tools_real)
    set(IDF_TOOLS_PATH "${_idf_tools_real}" CACHE PATH "ESP-IDF tools directory" FORCE)
endif()

if(NOT IDF_TARGET)
    set(IDF_TARGET "esp32" CACHE STRING "ESP-IDF target chip")
endif()

set(ENV{IDF_PATH} "${IDF_PATH}")
set(ENV{IDF_TOOLS_PATH} "${IDF_TOOLS_PATH}")
# IDF_TARGET decides which tool sets the export below considers required. Without
# it in the environment, "idf_tools.py export" demands the toolchains of every
# supported chip (riscv32-esp-elf for C3/C6/H2...) and fails on an installation
# that has only the esp32 target, which is exactly the case here.
set(ENV{IDF_TARGET} "${IDF_TARGET}")

find_package(Python3 COMPONENTS Interpreter REQUIRED)

if(NOT EXISTS "${IDF_PATH}/tools/idf.py")
    message(STATUS "ESP-IDF ${IDF_VERSION} is not present: cloning into ${IDF_PATH} (~1 GB, once)")
    find_package(Git REQUIRED)
    execute_process(
        COMMAND "${GIT_EXECUTABLE}" clone --branch "${IDF_VERSION}" --depth 1
                --recursive https://github.com/espressif/esp-idf.git "${IDF_PATH}"
        RESULT_VARIABLE _idf_clone_result)
    if(NOT _idf_clone_result EQUAL 0)
        message(FATAL_ERROR
            "Cloning ESP-IDF ${IDF_VERSION} failed (git exit code ${_idf_clone_result}). "
            "Delete ${IDF_PATH} and configure again.")
    endif()
endif()

if(NOT EXISTS "${IDF_TOOLS_PATH}/tools")
    message(STATUS "ESP-IDF tools for esp32 are not installed: running install.sh (~2-3 GB, once)")
    execute_process(
        COMMAND bash "${IDF_PATH}/install.sh" esp32
        WORKING_DIRECTORY "${IDF_PATH}"
        RESULT_VARIABLE _idf_install_result)
    if(NOT _idf_install_result EQUAL 0)
        message(FATAL_ERROR
            "install.sh for ESP-IDF failed (exit code ${_idf_install_result}). "
            "It needs python3-venv and a working internet connection.")
    endif()
endif()


# idf_tools.py knows where every tool landed; exporting its answer is exactly
# what export.sh does for an interactive shell.
execute_process(
    COMMAND "${Python3_EXECUTABLE}" "${IDF_PATH}/tools/idf_tools.py" export --format key-value
    OUTPUT_VARIABLE _idf_export
    ERROR_VARIABLE _idf_export_error
    RESULT_VARIABLE _idf_export_result)
if(NOT _idf_export_result EQUAL 0)
    # The stderr of idf_tools.py names the tool that is missing or rejected, which
    # is the only useful information here; swallowing it costs a debugging round.
    message(FATAL_ERROR
        "idf_tools.py export failed (exit code ${_idf_export_result}) "
        "with ${Python3_EXECUTABLE}:\n${_idf_export_error}")
endif()

string(REPLACE "\n" ";" _idf_export_lines "${_idf_export}")
foreach(_idf_line IN LISTS _idf_export_lines)
    if(_idf_line MATCHES "^([A-Za-z_][A-Za-z0-9_]*)=(.*)$")
        set(_idf_key "${CMAKE_MATCH_1}")
        set(_idf_value "${CMAKE_MATCH_2}")
        # idf_tools.py prints the tail of the new PATH as a literal "$PATH"
        # reference and leaves the expansion to the shell. CMake has no shell at
        # this point, so the current value is substituted here; without it the
        # child PATH loses /usr/bin and /bin, and git and ninja disappear.
        string(REPLACE "\$PATH" "$ENV{PATH}" _idf_value "${_idf_value}")
        set(ENV{${_idf_key}} "${_idf_value}")
    endif()
endforeach()
unset(_idf_export_lines)
unset(_idf_export)

# The generated build rules call the interpreter by bare name ("python ..."),
# and a build started from an ordinary shell has no such binary: the export above
# lived only inside this configure run. PYTHON is the cache variable IDF
# substitutes there, so it is pinned to the interpreter of the IDF environment.
if(DEFINED ENV{IDF_PYTHON_ENV_PATH} AND EXISTS "$ENV{IDF_PYTHON_ENV_PATH}/bin/python")
    set(PYTHON "$ENV{IDF_PYTHON_ENV_PATH}/bin/python" CACHE FILEPATH
        "Python interpreter of the ESP-IDF environment")
endif()

# --- the same environment for the build step -----------------------------
# ninja cannot carry an environment: the bootloader is a nested CMake project
# whose toolchain file looks the compiler up by name in PATH, so a build started
# from an ordinary shell fails there while everything else compiles fine.
# Instead of pinning versioned tool paths into the presets, every directory the
# export prepended (the ones under IDF_TOOLS_PATH) is flattened into one stable
# directory of symbolic links; the build preset only has to add that directory
# to PATH. It is a build artefact and is ignored by git.
set(_idf_bin_dir "${CMAKE_CURRENT_SOURCE_DIR}/.tools/bin")
file(REMOVE_RECURSE "${_idf_bin_dir}")
file(MAKE_DIRECTORY "${_idf_bin_dir}")

set(_idf_exported_dirs "$ENV{PATH}")
string(REPLACE ":" ";" _idf_exported_dirs "${_idf_exported_dirs}")
foreach(_idf_dir IN LISTS _idf_exported_dirs)
    if(NOT _idf_dir MATCHES "^${IDF_TOOLS_PATH}/" OR NOT IS_DIRECTORY "${_idf_dir}")
        continue()
    endif()
    file(GLOB _idf_entries "${_idf_dir}/*")
    foreach(_idf_entry IN LISTS _idf_entries)
        if(IS_DIRECTORY "${_idf_entry}")
            continue()
        endif()
        get_filename_component(_idf_name "${_idf_entry}" NAME)
        if(NOT EXISTS "${_idf_bin_dir}/${_idf_name}")
            file(CREATE_LINK "${_idf_entry}" "${_idf_bin_dir}/${_idf_name}" SYMBOLIC)
        endif()
    endforeach()
endforeach()

# The compiler checks below this point find xtensa-esp32-elf-gcc through PATH,
# which the export above has just extended.
