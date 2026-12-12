#pragma once

#include <QAbstractNativeEventFilter>
#include <QObject>
#include <QPointer>
#include <QQuickItem>
#include <QQuickWindow>

#include <windows.h>

// Album Drive's own window frame on Windows, ported from src/window_frame.py (WindowFrames): a frameless Qt Quick
// window that keeps Windows' resizing, snapping, shadow and rounded corners. WM_NCCALCSIZE drops the system caption,
// WM_NCHITTEST tells Windows where the edges and the drag area are, and presses on the edges start a system resize.
// The drag area is the QML item set as titleBar, minus any item in it that takes mouse buttons (a control).
class NativeFrame : public QObject, public QAbstractNativeEventFilter {
	Q_OBJECT
	Q_PROPERTY(QQuickItem *titleBar READ titleBar WRITE setTitleBar NOTIFY titleBarChanged)

public:
	explicit NativeFrame(QQuickWindow *window, QObject *parent = nullptr);
	~NativeFrame() override;

	QQuickItem *titleBar() const { return m_titleBar; }
	void setTitleBar(QQuickItem *item);

	// Call once the window is shown: puts WS_CAPTION back (for snapping and the maximize animation) and asks
	// for rounded corners.
	void prepare();
	HRESULT cornerResult() const { return m_cornerResult; }

	bool nativeEventFilter(const QByteArray &eventType, void *message, qintptr *result) override;

signals:
	void titleBarChanged();

private:
	int frameThickness() const;
	bool resizable() const;
	bool controlAt(const QPointF &scenePoint) const;
	LRESULT hitTest(int screenX, int screenY) const;

	QPointer<QQuickWindow> m_window;
	QPointer<QQuickItem> m_titleBar;
	HWND m_handle = nullptr;
	HRESULT m_cornerResult = E_PENDING;
};
