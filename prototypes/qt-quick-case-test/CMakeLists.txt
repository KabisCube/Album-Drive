cmake_minimum_required(VERSION 3.21)
project(QtQuickCaseTest LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 REQUIRED COMPONENTS Core Gui Quick)
qt_standard_project_setup(REQUIRES 6.5)

qt_add_executable(case_test main.cpp case_geometry.cpp case_geometry.h)
qt_add_qml_module(case_test
	URI CaseTest
	VERSION 1.0
	QML_FILES Main.qml CaseItem.qml CaseTexture.qml FilledPath.qml
)
target_link_libraries(case_test PRIVATE Qt6::Core Qt6::Gui Qt6::Quick)

if(ANDROID)
	# A phone app takes no arguments, so the scene from reference/make_reference.py is built in under :/scene.
	set(CASE_TEST_SCENE_FOLDER "" CACHE PATH "Folder holding scene.json and artwork.png from make_reference.py")
	if(NOT EXISTS "${CASE_TEST_SCENE_FOLDER}/scene.json")
		message(FATAL_ERROR "Set CASE_TEST_SCENE_FOLDER to a folder made by reference/make_reference.py")
	endif()
	qt_add_resources(case_test scene
		PREFIX /scene
		BASE "${CASE_TEST_SCENE_FOLDER}"
		FILES "${CASE_TEST_SCENE_FOLDER}/scene.json" "${CASE_TEST_SCENE_FOLDER}/artwork.png"
	)
endif()
