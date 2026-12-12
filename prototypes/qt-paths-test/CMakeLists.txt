cmake_minimum_required(VERSION 3.21)
project(QtPathsTest LANGUAGES CXX)

if(NOT WIN32)
	message(FATAL_ERROR "This test covers Windows path handling (src/file_paths.py)")
endif()

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(Qt6 REQUIRED COMPONENTS Core Gui Multimedia)
find_package(ZLIB)
find_package(TagLib 2 REQUIRED)
qt_standard_project_setup(REQUIRES 6.5)

qt_add_executable(paths_test main.cpp)
target_compile_definitions(paths_test PRIVATE UNICODE _UNICODE NOMINMAX WIN32_LEAN_AND_MEAN)
target_link_libraries(paths_test PRIVATE Qt6::Core Qt6::Gui Qt6::Multimedia TagLib::tag ole32 shell32)
