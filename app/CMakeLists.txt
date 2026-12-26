cmake_minimum_required(VERSION 3.21)
# 0.3.0 and up: the self-update offers no release below 0.3.0, which are the Python app's (app_updates.h).
project(AlbumDrive VERSION 0.3.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 6.5 REQUIRED COMPONENTS Core Gui Quick Concurrent Multimedia ShaderTools Sql Network)
qt_standard_project_setup(REQUIRES 6.5)
# No Qt Designer forms: where uic is found (Qt for Android) AUTOUIC would take settings/ui_scale.h for a form's header.
set(CMAKE_AUTOUIC OFF)
# Qt's recommended setting for QML files in sub-folders (https://doc.qt.io/qt-6/qt-cmake-policy-qtp0004.html).
qt_policy(SET QTP0004 NEW)
# A static TagLib (Android, Windows) links ZLIB::ZLIB but its CMake config does not look zlib up itself.
find_package(ZLIB)
# Every platform's TagLib must be built with the patches in prototypes/qt-taglib-test/taglib-patches.
find_package(TagLib 2 REQUIRED)

# Everything but the window, so the check programs in tests/ can use it too.
add_library(album_drive_core STATIC
	src/case/artwork_image.cpp src/case/artwork_image.h
	src/case/case_factory.cpp src/case/case_factory.h
	src/case/case_finish.cpp src/case/case_finish.h
	src/case/case_images.cpp src/case/case_images.h
	src/case/case_geometry.cpp src/case/case_geometry.h
	src/case/sleeve_store.cpp src/case/sleeve_store.h
	src/case/open_album_layout.cpp src/case/open_album_layout.h
	src/case/python_random.cpp src/case/python_random.h
	src/case/tray_color.cpp src/case/tray_color.h
	src/controls/control_shapes.cpp src/controls/control_shapes.h
	src/controls/raised_shapes.cpp src/controls/raised_shapes.h
	src/controls/slider_math.cpp src/controls/slider_math.h
	src/library/album_cache.cpp src/library/album_cache.h
	src/library/album_list_model.cpp src/library/album_list_model.h
	src/library/folder_browser.cpp src/library/folder_browser.h
	src/library/folder_listing.cpp src/library/folder_listing.h
	src/library/folder_probe.cpp src/library/folder_probe.h
	src/library/folder_search.cpp src/library/folder_search.h
	src/library/library_scan.cpp src/library/library_scan.h
	src/settings/app_settings.cpp src/settings/app_settings.h
	src/settings/first_run_examples.cpp src/settings/first_run_examples.h
	src/settings/error_log.cpp src/settings/error_log.h
	src/tags/tag_fields.cpp src/tags/tag_fields.h
	src/theme/artwork_theme.cpp src/theme/artwork_theme.h
	src/theme/color_rules.cpp src/theme/color_rules.h
	src/theme/theme_fade.cpp src/theme/theme_fade.h
)
target_include_directories(album_drive_core PUBLIC src)
target_link_libraries(album_drive_core PUBLIC Qt6::Core Qt6::Gui Qt6::Quick Qt6::Concurrent Qt6::Multimedia Qt6::Sql TagLib::tag)
# The ports of Python arithmetic (case finish, tray and theme colours) must round after every multiply and add, as
# Python does; a compiler may otherwise fuse a * b + c into one rounding (Clang does by default, and ARM phones have
# the instruction).
target_compile_options(album_drive_core PRIVATE $<$<CXX_COMPILER_ID:GNU,Clang,AppleClang>:-ffp-contract=off>)

add_executable(case_finish_dump tests/case_finish_dump.cpp)
target_link_libraries(case_finish_dump PRIVATE album_drive_core)

add_executable(tray_color_dump tests/tray_color_dump.cpp)
target_link_libraries(tray_color_dump PRIVATE album_drive_core)

add_executable(color_rules_dump tests/color_rules_dump.cpp)
target_link_libraries(color_rules_dump PRIVATE album_drive_core)
add_executable(slider_math_dump tests/slider_math_dump.cpp)
target_link_libraries(slider_math_dump PRIVATE album_drive_core)

add_executable(open_album_layout_dump tests/open_album_layout_dump.cpp)
target_link_libraries(open_album_layout_dump PRIVATE album_drive_core)

add_executable(theme_colors_dump tests/theme_colors_dump.cpp)
target_link_libraries(theme_colors_dump PRIVATE album_drive_core)

add_executable(first_run_example_dump tests/first_run_example_dump.cpp)
target_link_libraries(first_run_example_dump PRIVATE album_drive_core)

add_executable(sleeve_dump tests/sleeve_dump.cpp)
target_link_libraries(sleeve_dump PRIVATE album_drive_core)

add_executable(library_scan_dump tests/library_scan_dump.cpp)
target_link_libraries(library_scan_dump PRIVATE album_drive_core)

# Checks the error log on its own: error_log_check <case> <folder>.
add_executable(error_log_check tests/error_log_check.cpp)
target_link_libraries(error_log_check PRIVATE album_drive_core)

qt_add_executable(album-drive src/main.cpp src/playback/playback.cpp src/playback/playback.h
	src/stats/listening_stats.cpp src/stats/listening_stats.h
	src/stats/recap_albums.cpp src/stats/recap_albums.h src/playback/recap_music.cpp src/playback/recap_music.h
	src/playback/interface_sounds.cpp src/playback/interface_sounds.h src/playback/audio_devices.cpp
	src/playback/audio_devices.h src/playback/desktop_media.cpp src/playback/desktop_media.h)
# Qt6::Sql: the listening stats' and the album cache's SQLite files (its QSQLITE driver is part of Qt on every platform).
target_link_libraries(album-drive PRIVATE album_drive_core Qt6::Quick Qt6::Multimedia Qt6::Sql)
# linux_media: the media controls through MPRIS on the session bus, on Linux (not Android, whose Qt has no DBus).
if(CMAKE_SYSTEM_NAME STREQUAL "Linux")
	find_package(Qt6 REQUIRED COMPONENTS DBus)
	target_link_libraries(album-drive PRIVATE Qt6::DBus)
	target_compile_definitions(album-drive PRIVATE ALBUM_DRIVE_MPRIS)
endif()
# Check for updates (Qt6::Network) and, on Windows and Linux, installing them: release zips unpacked with minizip-ng
# (zlib license). Only a release build replaces its own files (ALBUM_DRIVE_SELF_UPDATE); any other build reports a
# newer release.
option(ALBUM_DRIVE_SELF_UPDATE "Let the app replace its own files with a newer release" OFF)
# --releases <url> points Check for updates at another release list, for checks. A build that installs updates
# accepts it only when asked (for the install check), so a release build never fetches from anywhere but GitHub.
option(ALBUM_DRIVE_RELEASES_OPTION "Accept --releases <url> in a build that installs updates (for checks only)" OFF)
if(NOT ALBUM_DRIVE_SELF_UPDATE OR ALBUM_DRIVE_RELEASES_OPTION)
	target_compile_definitions(album-drive PRIVATE ALBUM_DRIVE_RELEASES_OPTION)
endif()
target_sources(album-drive PRIVATE src/settings/app_updates.cpp src/settings/app_updates.h)
target_link_libraries(album-drive PRIVATE Qt6::Network)
if(NOT ANDROID)
	# minizip-ng's CMake config links ZLIB::ZLIB without finding it.
	find_package(ZLIB REQUIRED)
	find_package(minizip-ng CONFIG REQUIRED)
	target_link_libraries(album-drive PRIVATE MINIZIP::minizip-ng)
	if(ALBUM_DRIVE_SELF_UPDATE)
		target_compile_definitions(album-drive PRIVATE ALBUM_DRIVE_SELF_UPDATE)
	endif()
	# Checks install_archive's unpacking on its own: app_update_install <zip> <folder> [program name].
	add_executable(app_update_install tests/app_update_install.cpp src/settings/app_updates.cpp src/settings/app_updates.h)
	target_link_libraries(app_update_install PRIVATE Qt6::Core Qt6::Network MINIZIP::minizip-ng)
	target_include_directories(app_update_install PRIVATE src/settings)
endif()
# The Android package: the Python app's manifest entries and activity (android/), its id and SDK levels
# (scripts/build_android.py). ALBUM_DRIVE_ANDROID_PACKAGE can give a debug build another id, so it installs beside a
# release-signed install instead of replacing it.
set(ALBUM_DRIVE_ANDROID_PACKAGE "org.albumdrive.albumdrive" CACHE STRING "The Android application id")
# The version code as python-for-android makes it for the Python app (bootstraps/common/build/build.py): "10", the
# minimum SDK, then the version's parts at two digits each (0.2.16 with SDK 28 gave 1028216), so a release of the
# rewrite counts as newer and Android installs it over the Python app.
set(ALBUM_DRIVE_ANDROID_MIN_SDK 28)
set(ALBUM_DRIVE_VERSION_DIGITS 0)
foreach(part IN ITEMS ${PROJECT_VERSION_MAJOR} ${PROJECT_VERSION_MINOR} ${PROJECT_VERSION_PATCH})
	math(EXPR ALBUM_DRIVE_VERSION_DIGITS "${ALBUM_DRIVE_VERSION_DIGITS} * 100 + ${part}")
endforeach()
set(ALBUM_DRIVE_ANDROID_VERSION_CODE "10${ALBUM_DRIVE_ANDROID_MIN_SDK}${ALBUM_DRIVE_VERSION_DIGITS}")
if(ANDROID)
	message(STATUS "Android version code ${ALBUM_DRIVE_ANDROID_VERSION_CODE}")
	set_target_properties(album-drive PROPERTIES
		QT_ANDROID_PACKAGE_SOURCE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/android"
		QT_ANDROID_PACKAGE_NAME "${ALBUM_DRIVE_ANDROID_PACKAGE}"
		QT_ANDROID_APP_NAME "Album Drive"
		QT_ANDROID_VERSION_NAME "${PROJECT_VERSION}"
		QT_ANDROID_VERSION_CODE "${ALBUM_DRIVE_ANDROID_VERSION_CODE}"
		QT_ANDROID_MIN_SDK_VERSION ${ALBUM_DRIVE_ANDROID_MIN_SDK}
		QT_ANDROID_TARGET_SDK_VERSION 35)
endif()
# The app's version (the settings' Updates row shows it), from project().
target_compile_definitions(album-drive PRIVATE ALBUM_DRIVE_VERSION="${PROJECT_VERSION}")
# The QML type registrations Qt generates include the QML_ELEMENT headers by name.
target_include_directories(album-drive PRIVATE src/qml_support src/tags)
set_source_files_properties(qml/Theme.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)
set_source_files_properties(qml/KeyboardFocus.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)
set_source_files_properties(qml/Sounds.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)
set_source_files_properties(qml/ToolTips.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)
set_source_files_properties(qml/TouchPress.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)
qt_add_qml_module(album-drive
	URI AlbumDrive
	VERSION 1.0
	QML_FILES
		qml/Main.qml qml/Theme.qml qml/AlbumCase.qml qml/AlbumGrid.qml qml/AlbumView.qml qml/CaseStage.qml
		qml/FolderTree.qml qml/NowPlaying.qml qml/TransportBar.qml qml/Drive.qml
		qml/CaseItem.qml qml/CaseTexture.qml qml/FilledPath.qml qml/SplitGroove.qml qml/WheelSteps.qml qml/TopSnap.qml qml/TouchFlick.qml qml/TouchPress.qml qml/WheelClicks.qml qml/RaisedButton.qml qml/TabScrollButton.qml qml/ThicknessPop.qml qml/OpeningCut.qml qml/SnapPager.qml qml/PagedRow.qml qml/RaisedKnob.qml qml/Booklet.qml qml/TimelineSlider.qml qml/VolumeSlider.qml
		qml/TrackTable.qml qml/TrackRow.qml qml/TrackScrollBar.qml qml/EdgeFade.qml qml/CaseShadow.qml
		qml/WindowFrame.qml qml/WindowEdges.qml qml/TitleButton.qml qml/Logo.qml
		qml/MarqueeTitle.qml qml/AlbumHeader.qml qml/AlbumScaleIcon.qml qml/SortDropdown.qml qml/DropdownPopup.qml
		qml/FramedWindow.qml qml/FramedPage.qml qml/KeyboardFocus.qml qml/Sounds.qml qml/FocusUnderline.qml qml/FolderPicker.qml qml/ColorPicker.qml qml/ColorField.qml qml/SettingsWindow.qml qml/ThemedField.qml qml/SearchBar.qml qml/ContextMenu.qml qml/MenuScroll.qml qml/MenuPress.qml qml/SearchWiggle.qml
		qml/ToolTips.qml qml/ToolTipArea.qml qml/RaisedToolTip.qml
		qml/ThemedTextArea.qml qml/TagTable.qml qml/TagValueDialog.qml qml/MetadataEditor.qml qml/ChunkyCheckBox.qml qml/SettingsForm.qml qml/SettingsCatalog.js qml/ListeningText.js qml/Recap.qml qml/FirstRun.qml qml/StatusBar.qml
	SOURCES
		src/qml_support/once_per_frame.cpp src/qml_support/once_per_frame.h
		src/qml_support/halftone_fade.cpp src/qml_support/halftone_fade.h
		src/qml_support/key_presses.cpp src/qml_support/key_presses.h
		src/qml_support/wheel_log.cpp src/qml_support/wheel_log.h
		src/qml_support/user_input.cpp src/qml_support/user_input.h
		src/qml_support/window_place.cpp src/qml_support/window_place.h
		src/qml_support/keyboard_pan.cpp src/qml_support/keyboard_pan.h
		src/settings/ui_scale.cpp src/settings/ui_scale.h
		src/qml_support/interface_font.cpp src/qml_support/interface_font.h
		src/tags/metadata_session.cpp src/tags/metadata_session.h
)
# A flying case tinted as the dimmed grid behind an open album is (AlbumCase.qml).
qt_add_shaders(album-drive shaders PREFIX / FILES shaders/tint.frag)
# button_sounds and case_sounds: the click for each button depth, and the case opening and closing.
qt_add_resources(album-drive sounds PREFIX /sounds BASE ../assets/sounds FILES ../assets/sounds/button-01.wav
	../assets/sounds/button-02.wav ../assets/sounds/button-03.wav ../assets/sounds/button-04.wav
	../assets/sounds/button-05.wav ../assets/sounds/button-06.wav ../assets/sounds/button-07.wav
	../assets/sounds/button-08.wav ../assets/sounds/button-09.wav ../assets/sounds/button-10.wav
	../assets/sounds/button-11.wav ../assets/sounds/button-12.wav ../assets/sounds/case-open.wav
	../assets/sounds/case-close.wav)
qt_add_resources(album-drive fonts PREFIX /fonts BASE ../assets/fonts FILES ../assets/fonts/AlbumRound-Bold.ttf
	../assets/fonts/handwriting/AlbumMarker01-Regular.ttf ../assets/fonts/handwriting/AlbumMarker02-Regular.ttf
	../assets/fonts/handwriting/AlbumMarker03-Regular.ttf)
# font_support.load_round_fallbacks: the rounded CJK font Album Round falls back to for the characters it lacks (CJK
# titles, the stats' middle dot). 28 MB, so in big-resources mode, which skips compiling it as a C++ array, and stored
# uncompressed, so main.cpp can hand Qt the program's own copy instead of a second one.
qt_add_resources(album-drive round_fallback PREFIX /fonts BASE ../assets/fonts BIG_RESOURCES OPTIONS --no-compress
	FILES ../assets/fonts/cjk/ResourceHanRoundedSC-Bold.ttf)
