@echo off
rem Builds the Qt rewrite of Album Drive (app\) and opens it as a normal run: your own settings and saved music folder.
rem The first run sets up the build folder (app\build). Any arguments are passed on to the app, for example:
rem   open-album-drive.bat --frame system
rem   open-album-drive.bat --music D:\Music   (that folder for this run only)
setlocal

rem Tools and libraries on this PC
set "VCVARS=C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat"
set "QT_DIR=C:\Qt\6.12.1\msvc2022_64"
rem Patched TagLib, zlib and minizip-ng, built as Release static libraries
set "LIBRARIES_DIR=C:\AlbumDriveTests\taglib-patched-prefix"

rem Folders
set "APP_DIR=%~dp0app"
set "BUILD_DIR=%APP_DIR%\build"

call "%VCVARS%" >nul || goto failed
if not exist "%BUILD_DIR%\CMakeCache.txt" (
	cmake -S "%APP_DIR%" -B "%BUILD_DIR%" -G Ninja -DCMAKE_BUILD_TYPE=Release ^
		"-DCMAKE_PREFIX_PATH=%QT_DIR%;%LIBRARIES_DIR%" "-DZLIB_ROOT=%LIBRARIES_DIR%" || goto failed
)
cmake --build "%BUILD_DIR%" || goto failed

set "PATH=%QT_DIR%\bin;%PATH%"
cd /d "%APP_DIR%"
"%BUILD_DIR%\album-drive.exe" %*
exit /b

:failed
pause
exit /b 1
