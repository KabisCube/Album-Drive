#include "key_presses.h"

#include <QCoreApplication>
#include <QKeyEvent>
#include <QMouseEvent>
#include <QWheelEvent>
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

void KeyPresses::scroll(QWindow *window, const QPointF &point, int pixelY, int angleY, int phase) const
{
	if (window == nullptr)
		return;
	QWheelEvent event(point, window->mapToGlobal(point), QPoint(0, pixelY), QPoint(0, angleY), Qt::NoButton,
		Qt::NoModifier, Qt::ScrollPhase(phase), false);
	QCoreApplication::sendEvent(window, &event);
}
