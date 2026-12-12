#pragma once

#include <QString>
#include <QWindow>

// The window's taskbar identity (AppUserModelID) through its shell property store, as src/windows_identity.py
// sets it so the window groups under the pinned icon. Returns an empty string, or the failure, as text.
QString setWindowAppId(QWindow *window, const QString &appId);
QString windowAppId(QWindow *window);
