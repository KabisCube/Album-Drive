cmake_minimum_required(VERSION 3.21)
project(QtQuickAnimationTest LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 REQUIRED COMPONENTS Core Gui Quick)
qt_standard_project_setup(REQUIRES 6.5)

qt_add_executable(animation_test
	main.cpp
	case_geometry.cpp case_geometry.h
	case_factory.cpp case_factory.h
	frame_meter.cpp frame_meter.h
	test_log.cpp test_log.h
	scratch_images.cpp scratch_images.h
)
qt_add_qml_module(animation_test
	URI AnimationTest
	VERSION 1.0
	QML_FILES Main.qml CaseItem.qml CaseTexture.qml FilledPath.qml CreateBench.qml
)
target_link_libraries(animation_test PRIVATE Qt6::Core Qt6::Gui Qt6::Quick)

if(ANDROID)
	# A phone app takes no arguments, so the scene from scene/make_scene.py is built in under :/scene.
	set(ANIMATION_TEST_SCENE_FOLDER "" CACHE PATH "Folder made by scene/make_scene.py")
	if(NOT EXISTS "${ANIMATION_TEST_SCENE_FOLDER}/scene.json")
		message(FATAL_ERROR "Set ANIMATION_TEST_SCENE_FOLDER to a folder made by scene/make_scene.py")
	endif()
	file(GLOB scene_files "${ANIMATION_TEST_SCENE_FOLDER}/scene.json" "${ANIMATION_TEST_SCENE_FOLDER}/artwork-*.png"
		"${ANIMATION_TEST_SCENE_FOLDER}/artwork-*.jpg")
	# BIG_RESOURCES: a real-size scene holds tens of MB of covers; compiled as C++ arrays they would take the
	# compiler gigabytes of memory.
	qt_add_resources(animation_test scene PREFIX /scene BASE "${ANIMATION_TEST_SCENE_FOLDER}" BIG_RESOURCES FILES ${scene_files})
endif()
