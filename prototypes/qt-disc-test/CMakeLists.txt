cmake_minimum_required(VERSION 3.21)
project(QtDiscTest LANGUAGES CXX)

if(NOT WIN32)
	message(FATAL_ERROR "This test covers the Windows-only CD code (src/optical_discs.py)")
endif()

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 REQUIRED COMPONENTS Core Multimedia)
qt_standard_project_setup(REQUIRES 6.5)

qt_add_executable(disc_test
	main.cpp
	optical_disc.cpp optical_disc.h
)
target_compile_definitions(disc_test PRIVATE UNICODE _UNICODE NOMINMAX WIN32_LEAN_AND_MEAN)
target_link_libraries(disc_test PRIVATE Qt6::Core Qt6::Multimedia)
