cmake_minimum_required(VERSION 3.21)
project(QtUpdateTest LANGUAGES CXX)

if(NOT WIN32)
	message(FATAL_ERROR "This test covers replacing a running program's files on Windows (src/app_updates.py)")
endif()

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(TEST_VERSION 1 CACHE STRING "The version this build reports")

find_package(Qt6 REQUIRED COMPONENTS Core Gui)
qt_standard_project_setup(REQUIRES 6.5)

qt_add_executable(update_test main.cpp)
target_compile_definitions(update_test PRIVATE TEST_VERSION=${TEST_VERSION})
target_link_libraries(update_test PRIVATE Qt6::Core Qt6::Gui)
