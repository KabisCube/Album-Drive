// QWidget.saveGeometry and restoreGeometry for the main window (PlayerWindow: window_geometry): where the window
// was left, kept on a screen that is there now.
#pragma once

#include <QObject>
#include <QRect>
#include <QSize>

class QWindow;

class WindowPlace : public QObject
{
	Q_OBJECT
	// Whether the system lets a window know and choose its place on the screen (Wayland does not: there only the
	// size is kept).
	Q_PROPERTY(bool positioned READ positioned CONSTANT)

public:
	using QObject::QObject;

	bool positioned() const;
	// The saved place, fitted onto the screens there are now (as restoreGeometry): on the screen it overlaps most, no
	// bigger than that screen's available area and moved inside it; one on no screen is centred on the primary
	// screen. Without positioned, only the size is fitted (to the primary screen).
	Q_INVOKABLE QRect fitted(const QRect &saved) const;
	// The available area of the screen a window is on (QWidget.screen().availableGeometry()), the primary screen's
	// without one.
	Q_INVOKABLE QSize availableSize(QWindow *window) const;
};
