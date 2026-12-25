// runtime_errors.RuntimeErrorLog: what goes wrong while the app runs is written to files the user can send.
//   errors.log  every Qt message from info up (the app's own warnings are Qt messages too), and C++ exceptions nothing
//               caught, one line each: "2026-12-25 10:00:00,123 WARNING Qt [category] message". It is rotated as
//               Python's RotatingFileHandler does it (1 MiB, two older files: errors.log.1 and errors.log.2).
//   crash.log   a fatal signal (faulthandler's: segmentation fault, abort, bus error, illegal instruction, floating
//               point error) and the crashing thread's stack, written from the signal handler; the signal then goes on
//               to the handler that was there before (the system's crash reporting).
// The messages still go on to Qt's own handler (the terminal), but for FFmpeg's "Estimating duration from bitrate"
// note, which is only logged, as info.
#pragma once

#include <QString>

namespace ErrorLog {
// install_error_log: logs into folder, or, when that cannot be written, the app's local data folder's logs folder
// (QStandardPaths::AppLocalDataLocation). Python uses build/logs for runs from the source and logs beside a packaged
// app; here folder is the program's own folder's logs (a build's, or an installed copy's). The path of the folder
// written to, or empty when neither could be (the messages then only go to Qt's handler).
QString install(const QString &folder);
// The folder chosen by install (empty before it, or when nothing could be written).
QString folder();
}
