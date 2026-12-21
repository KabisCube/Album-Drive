#include "key_presses.h"

#include <QCoreApplication>
#include <QKeyEvent>
#include <QMouseEvent>
#include <QWheelEvent>
#include <QWindow>

// QtGui's shortcut try for a key that did not come from the system (exported for QTest, qtestkeyboard.h, and declared
// so by Qt Quick's delivery agent too): true when a shortcut took the key.
extern Q_GUI_EXPORT bool qt_sendShortcutOverrideEvent(QObject *o, ulong timestamp, int k, Qt::KeyboardModifiers mods,
	const QString &text, bool autorep, ushort count);

KeyPresses::KeyPresses(QObject *parent) : QObject(parent) {}

namespace {
// The character a printable key types (the Latin-1 keys from Space to the tilde), as a keyboard sends it.
QString typedText(int key, Qt::KeyboardModifiers modifiers)
{
	if (key < Qt::Key_Space || key > Qt::Key_AsciiTilde || (modifiers & (Qt::ControlModifier | Qt::AltModifier | Qt::MetaModifier)))
		return {};
	const QChar typed(key);
	return modifiers & Qt::ShiftModifier ? QString(typed) : QString(typed).toLower();
}
}

void KeyPresses::press(QWindow *window, int key, int modifiers) const
{
	if (window == nullptr)
		return;
	const auto keyModifiers = Qt::KeyboardModifiers(modifiers);
	const QString text = typedText(key, keyModifiers);
	const bool notAutoRepeat = false;
	const ushort onePress = 1;
	const ulong noTimestamp = 0;
	QObject *focused = window->focusObject() != nullptr ? window->focusObject() : window;
	if (!qt_sendShortcutOverrideEvent(focused, noTimestamp, key, keyModifiers, text, notAutoRepeat, onePress)) {
		QKeyEvent down(QEvent::KeyPress, key, keyModifiers, text);
		QCoreApplication::sendEvent(window, &down);
	}
	QKeyEvent up(QEvent::KeyRelease, key, keyModifiers, text);
	QCoreApplication::sendEvent(window, &up);
}

void KeyPresses::click(QWindow *window, const QPointF &point) const
{
	if (window == nullptr)
		return;
	const QPointF global = window->mapToGlobal(point);
	QMouseEvent down(QEvent::MouseButtonPress, point, global, Qt::LeftButton, Qt::LeftButton, Qt::NoModifier);
	QCoreApplication::sendEvent(window, &down);
	QMouseEvent up(QEvent::MouseButtonRelease, point, global, Qt::LeftButton, Qt::NoButton, Qt::NoModifier);
	QCoreApplication::sendEvent(window, &up);
}

void KeyPresses::move(QWindow *window, const QPointF &point) const
{
	if (window == nullptr)
		return;
	QMouseEvent moved(QEvent::MouseMove, point, window->mapToGlobal(point), Qt::NoButton, Qt::NoButton, Qt::NoModifier);
	QCoreApplication::sendEvent(window, &moved);
}

void KeyPresses::pressAt(QWindow *window, const QPointF &point) const
{
	if (window == nullptr)
		return;
	QMouseEvent down(QEvent::MouseButtonPress, point, window->mapToGlobal(point), Qt::LeftButton, Qt::LeftButton,
		Qt::NoModifier);
	QCoreApplication::sendEvent(window, &down);
}

void KeyPresses::moveHeld(QWindow *window, const QPointF &point) const
{
	if (window == nullptr)
		return;
	QMouseEvent moved(QEvent::MouseMove, point, window->mapToGlobal(point), Qt::NoButton, Qt::LeftButton,
		Qt::NoModifier);
	QCoreApplication::sendEvent(window, &moved);
}

void KeyPresses::releaseAt(QWindow *window, const QPointF &point) const
{
	if (window == nullptr)
		return;
	QMouseEvent up(QEvent::MouseButtonRelease, point, window->mapToGlobal(point), Qt::LeftButton, Qt::NoButton,
		Qt::NoModifier);
	QCoreApplication::sendEvent(window, &up);
}

void KeyPresses::scroll(QWindow *window, const QPointF &point, int pixelY, int angleY, int phase) const
{
	if (window == nullptr)
		return;
	QWheelEvent event(point, window->mapToGlobal(point), QPoint(0, pixelY), QPoint(0, angleY), Qt::NoButton,
		Qt::NoModifier, Qt::ScrollPhase(phase), false);
	QCoreApplication::sendEvent(window, &event);
}
