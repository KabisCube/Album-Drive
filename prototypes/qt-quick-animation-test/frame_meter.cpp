#include "frame_meter.h"

#include <QMutexLocker>
#include <QQuickWindow>
#include <QScreen>
#include <algorithm>
#include <cmath>

namespace {
constexpr double kNanosecondsPerMillisecond = 1e6;
constexpr double kMillisecondsPerSecond = 1000.0;
constexpr double kMissedFrameFactor = 1.5;
constexpr double kPercent95 = 0.95;
constexpr double kPercent99 = 0.99;
constexpr double kMedian = 0.5;

double percentile(const QVector<double> &sorted, double share)
{
	if (sorted.isEmpty())
		return 0;
	const int index = std::min(int(sorted.size()) - 1, int(std::floor(sorted.size() * share)));
	return sorted[index];
}
} // namespace

FrameMeter::FrameMeter(QQuickWindow *window, QObject *parent) : QObject(parent), m_window(window)
{
	m_clock.start();
	// frameSwapped can come from the scene graph's render thread, so record directly, under a lock.
	connect(window, &QQuickWindow::frameSwapped, this, [this]() {
		QMutexLocker locker(&m_mutex);
		if (m_recording)
			m_stamps.append(m_clock.nsecsElapsed());
	}, Qt::DirectConnection);
}

double FrameMeter::nowMs() const
{
	return m_clock.nsecsElapsed() / kNanosecondsPerMillisecond;
}

void FrameMeter::begin()
{
	QMutexLocker locker(&m_mutex);
	m_stamps.clear();
	m_recording = true;
}

QVariantMap FrameMeter::end()
{
	QVector<qint64> stamps;
	{
		QMutexLocker locker(&m_mutex);
		m_recording = false;
		stamps = m_stamps;
	}
	const double refreshHz = m_window->screen() ? m_window->screen()->refreshRate() : 0;
	const double refreshMs = refreshHz > 0 ? kMillisecondsPerSecond / refreshHz : 0;
	QVector<double> gaps;
	for (int index = 1; index < stamps.size(); ++index)
		gaps.append((stamps[index] - stamps[index - 1]) / kNanosecondsPerMillisecond);
	std::sort(gaps.begin(), gaps.end());
	const int missed = int(std::count_if(gaps.begin(), gaps.end(), [refreshMs](double gap) { return gap > refreshMs * kMissedFrameFactor; }));
	const double seconds = stamps.size() > 1 ? (stamps.last() - stamps.first()) / kNanosecondsPerMillisecond / kMillisecondsPerSecond : 0;
	return {{QStringLiteral("frames"), int(stamps.size())},
			{QStringLiteral("seconds"), seconds},
			{QStringLiteral("refreshHz"), refreshHz},
			{QStringLiteral("medianMs"), percentile(gaps, kMedian)},
			{QStringLiteral("p95Ms"), percentile(gaps, kPercent95)},
			{QStringLiteral("p99Ms"), percentile(gaps, kPercent99)},
			{QStringLiteral("maxMs"), gaps.isEmpty() ? 0.0 : gaps.last()},
			{QStringLiteral("missedShare"), gaps.isEmpty() ? 0.0 : double(missed) / gaps.size()}};
}
