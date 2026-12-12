cmake_minimum_required(VERSION 3.21)
project(QtMediaKeysTest LANGUAGES CXX)

if(NOT WIN32)
	message(FATAL_ERROR "This test covers Windows media keys through SystemMediaTransportControls")
endif()

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 REQUIRED COMPONENTS Core Gui Quick Multimedia)
qt_standard_project_setup(REQUIRES 6.5)

qt_add_executable(media_keys_test
	main.cpp
	media_controls.cpp media_controls.h
	player.cpp player.h
	session_checks.cpp session_checks.h
)
qt_add_qml_module(media_keys_test
	URI MediaKeysTest
	VERSION 1.0
	QML_FILES Main.qml
)
target_compile_definitions(media_keys_test PRIVATE UNICODE _UNICODE NOMINMAX WIN32_LEAN_AND_MEAN)
target_compile_options(media_keys_test PRIVATE /EHsc /bigobj)
target_link_libraries(media_keys_test PRIVATE Qt6::Core Qt6::Gui Qt6::Quick Qt6::Multimedia windowsapp shell32 ole32 propsys)
