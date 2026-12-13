cmake_minimum_required(VERSION 3.21)
project(QtAndroidMediaKeysTest LANGUAGES CXX)

if(NOT ANDROID)
	message(FATAL_ERROR "The Android media keys test builds for Android only (qt-cmake from Qt for Android).")
endif()

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 REQUIRED COMPONENTS Core Gui Quick Multimedia)
qt_standard_project_setup(REQUIRES 6.5)

qt_add_executable(media_keys_test
	main.cpp
	media_keys_test.cpp media_keys_test.h
	media_session.cpp media_session.h
)
qt_add_qml_module(media_keys_test
	URI MediaKeysTest
	VERSION 1.0
	QML_FILES Main.qml
)
target_link_libraries(media_keys_test PRIVATE Qt6::Core Qt6::Gui Qt6::Quick Qt6::Multimedia)

# The manifest (playback permissions, the media service) and the service's Java code live in android/.
set_target_properties(media_keys_test PROPERTIES
	QT_ANDROID_PACKAGE_SOURCE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/android"
	QT_ANDROID_PACKAGE_NAME "org.albumdrive.mediakeystest"
	QT_ANDROID_APP_NAME "Media keys test")

# The looping track: background-long.flac from ../qt-audio-android-test/make_tracks.sh (a beeping tone).
set(MEDIA_KEYS_TEST_TRACK "" CACHE FILEPATH "background-long.flac made by qt-audio-android-test/make_tracks.sh")
if(NOT EXISTS "${MEDIA_KEYS_TEST_TRACK}")
	message(FATAL_ERROR "Set MEDIA_KEYS_TEST_TRACK to background-long.flac made by qt-audio-android-test/make_tracks.sh")
endif()
# Built in as :/track.flac (main.cpp copies it to a plain file for the player).
set_source_files_properties("${MEDIA_KEYS_TEST_TRACK}" PROPERTIES QT_RESOURCE_ALIAS track.flac)
qt_add_resources(media_keys_test track PREFIX / FILES "${MEDIA_KEYS_TEST_TRACK}")
