#include "key_presses.h"

#include <QCoreApplication>
#include <QKeyEvent>
#include <QWindow>

KeyPresses::KeyPresses(QObject *parent) : QObject(parent) {}

void KeyPresses::press(QWindow *window, int key, int modifiers) const
{
	if (window == nullptr)
		return;
	const auto keyModifiers = Qt::KeyboardModifiers(modifiers);
	QKeyEvent down(QEvent::KeyPress, key, keyModifiers);
	QCoreApplication::sendEvent(window, &down);
	QKeyEvent up(QEvent::KeyRelease, key, keyModifiers);
	QCoreApplication::sendEvent(window, &up);
}
