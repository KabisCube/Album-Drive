cmake_minimum_required(VERSION 3.21)
project(QtWindowsTest LANGUAGES CXX)

if(NOT WIN32)
	message(FATAL_ERROR "This test covers Windows-only features (src/window_frame.py, src/windows_taskbar.py, src/windows_identity.py)")
endif()

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 REQUIRED COMPONENTS Core Gui Quick)
qt_standard_project_setup(REQUIRES 6.5)

qt_add_executable(windows_test
	main.cpp
	native_frame.cpp native_frame.h
	taskbar_buttons.cpp taskbar_buttons.h
	window_identity.cpp window_identity.h
	frame_checks.cpp frame_checks.h
	title_bar_fade.cpp title_bar_fade.h
)
qt_add_qml_module(windows_test
	URI WindowsTest
	VERSION 1.0
	QML_FILES Main.qml TitleButton.qml
)
target_compile_definitions(windows_test PRIVATE UNICODE _UNICODE NOMINMAX WIN32_LEAN_AND_MEAN)
target_link_libraries(windows_test PRIVATE Qt6::Core Qt6::Gui Qt6::Quick dwmapi ole32 shell32 user32 gdi32 propsys)
