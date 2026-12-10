cmake_minimum_required(VERSION 3.16)

# The bootstrap line must run before project.cmake: it provides IDF_PATH, the
# tools directory and the environment IDF looks its xtensa toolchain up in.
include("${CMAKE_CURRENT_LIST_DIR}/cmake/idf-bootstrap.cmake")

include("$ENV{IDF_PATH}/tools/cmake/project.cmake")
project(modbus_gateway)
