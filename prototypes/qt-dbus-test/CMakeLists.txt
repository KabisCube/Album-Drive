cmake_minimum_required(VERSION 3.21)
project(QtDBusMprisTest LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 REQUIRED COMPONENTS Core DBus)

add_executable(mpris_test main.cpp)
target_link_libraries(mpris_test PRIVATE Qt6::Core Qt6::DBus)
