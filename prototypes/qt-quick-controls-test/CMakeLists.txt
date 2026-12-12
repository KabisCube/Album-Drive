cmake_minimum_required(VERSION 3.21)
project(QtQuickControlsTest LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 REQUIRED COMPONENTS Core Gui Quick)
qt_standard_project_setup(REQUIRES 6.5)

qt_add_executable(controls_test main.cpp controls_geometry.cpp controls_geometry.h)
qt_add_qml_module(controls_test
	URI ControlsTest
	VERSION 1.0
	QML_FILES Main.qml FilledPath.qml IconItem.qml
)
target_link_libraries(controls_test PRIVATE Qt6::Core Qt6::Gui Qt6::Quick)

if(ANDROID)
	# A phone app takes no arguments, so the scene from reference/make_reference.py is built in under :/scene.
	set(CONTROLS_TEST_SCENE_FOLDER "" CACHE PATH "Folder holding scene.json and font.ttf from make_reference.py")
	if(NOT EXISTS "${CONTROLS_TEST_SCENE_FOLDER}/scene.json")
		message(FATAL_ERROR "Set CONTROLS_TEST_SCENE_FOLDER to a folder made by reference/make_reference.py")
	endif()
	qt_add_resources(controls_test scene
		PREFIX /scene
		BASE "${CONTROLS_TEST_SCENE_FOLDER}"
		FILES "${CONTROLS_TEST_SCENE_FOLDER}/scene.json" "${CONTROLS_TEST_SCENE_FOLDER}/font.ttf"
	)
endif()
