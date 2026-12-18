// For the development checks (Drive.qml): presses and lets go of a key in a window, as the keyboard would, so the
// routes can try the keyboard focus without a person at the keys.
#pragma once

#include <QObject>
#include <QWindow>
#include <QtQml/qqmlregistration.h>

class KeyPresses : public QObject
{
	Q_OBJECT
	QML_ELEMENT
	QML_SINGLETON

public:
	explicit KeyPresses(QObject *parent = nullptr);

	// The key goes to the window's focused item, with these modifiers (Qt.ShiftModifier and so on).
	Q_INVOKABLE void press(QWindow *window, int key, int modifiers = 0) const;
};
