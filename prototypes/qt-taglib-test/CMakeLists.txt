cmake_minimum_required(VERSION 3.21)
project(QtTagLibTest LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# Qt Core for JSON and text, Qt Gui for decoding cover images (the size and the "is it readable" check).
find_package(Qt6 REQUIRED COMPONENTS Core Gui)
if(ANDROID)
	# The static TagLib built for Android links ZLIB::ZLIB but its CMake config does not look zlib up itself.
	find_package(ZLIB REQUIRED)
endif()
find_package(TagLib 2 REQUIRED)

qt_add_executable(tag_tool
	main.cpp
	tag_fields.cpp tag_fields.h
)
target_link_libraries(tag_tool PRIVATE Qt6::Core Qt6::Gui TagLib::tag)

if(ANDROID)
	# Qt on Android needs its Java activity, so the tool is an APK that runs "check" on built-in inputs
	# and prints to logcat (see main.cpp). A plain adb shell program crashes in QCoreApplication (no JVM).
	set_target_properties(tag_tool PROPERTIES
		QT_ANDROID_PACKAGE_NAME "org.albumdrive.tagtest"
		QT_ANDROID_APP_NAME "Tag test")
	# "scan" reads a music folder the way the app does on Android: with All files access (granted with adb).
	qt_add_android_permission(tag_tool NAME android.permission.MANAGE_EXTERNAL_STORAGE)
	set(TAG_TEST_INPUTS_FOLDER "" CACHE PATH "Folder made by make_check_inputs.py")
	if(NOT EXISTS "${TAG_TEST_INPUTS_FOLDER}/request.json")
		message(FATAL_ERROR "Set TAG_TEST_INPUTS_FOLDER to a folder made by make_check_inputs.py")
	endif()
	file(GLOB input_files "${TAG_TEST_INPUTS_FOLDER}/*")
	qt_add_resources(tag_tool inputs PREFIX /inputs BASE "${TAG_TEST_INPUTS_FOLDER}" FILES ${input_files})
endif()
