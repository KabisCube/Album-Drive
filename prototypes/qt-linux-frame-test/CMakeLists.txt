cmake_minimum_required(VERSION 3.21)
project(QtLinuxFrameTest LANGUAGES CXX)

# The Linux half of the app's window frame, its desktop identity and MPRIS media keys (X11 and Wayland).
if(NOT CMAKE_SYSTEM_NAME STREQUAL "Linux" OR ANDROID)
	message(FATAL_ERROR "qt-linux-frame-test is for Linux desktops only")
endif()

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 REQUIRED COMPONENTS Core Gui Quick DBus)
qt_standard_project_setup(REQUIRES 6.5)

qt_add_executable(linux_frame_test main.cpp media_player_bus.cpp media_player_bus.h)
qt_add_qml_module(linux_frame_test
	URI LinuxFrameTest
	VERSION 1.0
	QML_FILES Main.qml
)
# The app's own icon, as app_identity.configure_app sets it.
set(APP_ICONS_FOLDER "${CMAKE_CURRENT_SOURCE_DIR}/../../assets/icons")
qt_add_resources(linux_frame_test icon PREFIX /icons BASE "${APP_ICONS_FOLDER}" FILES "${APP_ICONS_FOLDER}/album-drive.png")
target_link_libraries(linux_frame_test PRIVATE Qt6::Core Qt6::Gui Qt6::Quick Qt6::DBus)
