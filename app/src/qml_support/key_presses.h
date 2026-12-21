// For the development checks (Drive.qml): presses and lets go of a key in a window, as the keyboard would, or of the
// left mouse button at a point, as the mouse would, so the routes can try them without a person at the computer.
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

	// The key goes to the window as the system delivers one (QGuiApplicationPrivate::processKeyEvent): the window's
	// shortcuts are tried first, and the key goes on to the focused item only if none took it. A printable key
	// carries its character, so text fields type it. Modifiers as Qt.ShiftModifier and so on.
	Q_INVOKABLE void press(QWindow *window, int key, int modifiers = 0) const;
	// A left click at the point, in the window's coordinates.
	Q_INVOKABLE void click(QWindow *window, const QPointF &point) const;
	// The pointer moved to the point with no button held, in the window's coordinates (hover).
	Q_INVOKABLE void move(QWindow *window, const QPointF &point) const;
	// A drag with the left button, in the window's coordinates: the press, the pointer moving with the button held,
	// and the release.
	Q_INVOKABLE void pressAt(QWindow *window, const QPointF &point) const;
	Q_INVOKABLE void moveHeld(QWindow *window, const QPointF &point) const;
	Q_INVOKABLE void releaseAt(QWindow *window, const QPointF &point) const;
	// A scroll event at the point: pixelY as a touchpad gives it (0 for a wheel), angleY as a wheel's (or the
	// touchpad's matching angle), phase a Qt::ScrollPhase (Qt.NoScrollPhase for a wheel).
	Q_INVOKABLE void scroll(QWindow *window, const QPointF &point, int pixelY, int angleY, int phase) const;
};
