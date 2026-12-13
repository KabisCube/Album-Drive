cmake_minimum_required(VERSION 3.21)
project(QtGraphicsApiTest LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(Qt6 REQUIRED COMPONENTS Core Gui Quick)
qt_standard_project_setup(REQUIRES 6.5)

qt_add_executable(graphics_api_test main.cpp)
qt_add_qml_module(graphics_api_test
	URI GraphicsApiTest
	VERSION 1.0
	QML_FILES Main.qml
)
target_link_libraries(graphics_api_test PRIVATE Qt6::Core Qt6::Gui Qt6::Quick)
