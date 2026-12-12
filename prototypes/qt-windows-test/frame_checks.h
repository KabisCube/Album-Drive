#pragma once

#include <QDir>
#include <QImage>
#include <QPointF>
#include <QQuickView>
#include <QStringList>

#include <functional>

#include <windows.h>

class NativeFrame;
class TaskbarButtons;

// Checks the frame, the taskbar buttons and the window's identity by sending Windows messages to the test's own
// window and looking at what Windows reports back. Nothing outside the test's window is touched.
class FrameChecks {
public:
	FrameChecks(QQuickView *view, NativeFrame *frame, TaskbarButtons *taskbar, const QDir &outputFolder);

	// Runs every check and returns how many failed. The pictures go to the output folder.
	int run();
	// The frame=qt variant: Qt's own ExpandedClientAreaHint instead of NativeFrame. Reports what Windows does, no verdicts.
	void reportQtHints();
	// Resizes the window in small steps from the right and from the left edge, as a drag does, and reports how much
	// of the window is black on screen right after each step (content Qt Quick has not drawn yet).
	void measureResizeGap();
	void writeLog();

private:
	void line(const QString &text);
	void check(const QString &name, bool passed, const QString &detail = QString());
	bool waitUntil(const std::function<bool()> &condition, int timeoutMs);
	void settle();

	HWND handle() const;
	RECT windowRect() const;
	RECT clientRectOnScreen() const;
	POINT screenPointOf(const QString &itemName, qreal xShare = 0.5, qreal yShare = 0.5) const;
	LRESULT hitTestAt(POINT screenPoint) const;
	QString hitName(LRESULT hit) const;
	void checkHit(const QString &name, POINT screenPoint, LRESULT expected);
	QImage printWindow() const;
	QImage screenCapture() const;

	void checkStyle(const QString &when);
	void checkPicture();
	void checkRestoredHits();
	void checkResize();
	void checkMaximized();
	void checkMinimizeRestore();
	void checkTaskbar();
	void checkIdentity();

	QQuickView *m_view;
	NativeFrame *m_frame;
	TaskbarButtons *m_taskbar;
	QDir m_outputFolder;
	QStringList m_lines;
	int m_failures = 0;
	int m_framesSwapped = 0;
	int m_taskbarChanges = 0;
};
