// Records when each frame is presented, and summarises the gaps between frames against the screen's refresh.
#pragma once

#include <QElapsedTimer>
#include <QMutex>
#include <QObject>
#include <QVariantMap>
#include <QVector>

class QQuickWindow;

class FrameMeter : public QObject
{
	Q_OBJECT

public:
	explicit FrameMeter(QQuickWindow *window, QObject *parent = nullptr);

	Q_INVOKABLE void begin();
	// {frames, seconds, refreshHz, medianMs, p95Ms, p99Ms, maxMs, missedShare} since begin.
	// A frame counts as missed when its gap is over 1.5 refresh intervals: at least one refresh went by without a new frame.
	Q_INVOKABLE QVariantMap end();
	// Milliseconds on the meter's monotonic clock, with sub-millisecond resolution, for timing QML handlers.
	Q_INVOKABLE double nowMs() const;

private:
	QQuickWindow *m_window;
	QElapsedTimer m_clock;
	QMutex m_mutex;
	QVector<qint64> m_stamps;
	bool m_recording = false;
};
