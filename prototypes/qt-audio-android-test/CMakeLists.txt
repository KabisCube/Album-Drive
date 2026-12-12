cmake_minimum_required(VERSION 3.21)
project(QtAudioTest LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 REQUIRED COMPONENTS Core Gui Quick Multimedia MultimediaPrivate)
qt_standard_project_setup(REQUIRES 6.5)

qt_add_executable(audio_test
	main.cpp
	media_session.cpp media_session.h
	track_player.cpp track_player.h
	test_log.cpp test_log.h
)
qt_add_qml_module(audio_test
	URI AudioTest
	VERSION 1.0
	QML_FILES Main.qml
)
# Qt::MultimediaPrivate only for the backend's name in the log (QPlatformMediaIntegration).
target_link_libraries(audio_test PRIVATE Qt6::Core Qt6::Gui Qt6::Quick Qt6::Multimedia Qt6::MultimediaPrivate)

if(ANDROID)
	# The manifest (playback permissions, the media service) and the service's Java code live in android/.
	set_target_properties(audio_test PROPERTIES
		QT_ANDROID_PACKAGE_SOURCE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/android"
		QT_ANDROID_PACKAGE_NAME "org.albumdrive.audiotest"
		QT_ANDROID_APP_NAME "Audio test")
	# A phone app takes no arguments, so the tracks from make_tracks.sh are built in under :/tracks.
	set(AUDIO_TEST_TRACKS_FOLDER "" CACHE PATH "Folder made by make_tracks.sh")
	if(NOT EXISTS "${AUDIO_TEST_TRACKS_FOLDER}/click.wav")
		message(FATAL_ERROR "Set AUDIO_TEST_TRACKS_FOLDER to a folder made by make_tracks.sh")
	endif()
	file(GLOB track_files "${AUDIO_TEST_TRACKS_FOLDER}/*")
	qt_add_resources(audio_test tracks PREFIX /tracks BASE "${AUDIO_TEST_TRACKS_FOLDER}" FILES ${track_files})
endif()
