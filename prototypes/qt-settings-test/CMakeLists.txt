cmake_minimum_required(VERSION 3.21)
project(QtSettingsTest LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(Qt6 REQUIRED COMPONENTS Core)
qt_standard_project_setup(REQUIRES 6.5)

qt_add_executable(settings_dump main.cpp)
target_link_libraries(settings_dump PRIVATE Qt6::Core)
