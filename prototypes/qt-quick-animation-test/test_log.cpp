#include "test_log.h"

#include <QCoreApplication>
#include <QFile>
#include <QTextStream>

namespace {
constexpr int kPercent = 100;
}

TestLog::TestLog(const QDir &outputFolder, QObject *parent) : QObject(parent), m_outputFolder(outputFolder) {}

void TestLog::line(const QString &text)
{
	m_lines.append(text);
	QTextStream(stdout) << text << Qt::endl;
#ifdef Q_OS_ANDROID
	qInfo().noquote() << text;
#endif
}

void TestLog::scene(const QString &name, const QVariantMap &frames, const QVariantMap &work)
{
	auto number = [](const QVariant &value, int decimals) { return QString::number(value.toDouble(), 'f', decimals); };
	line(QStringLiteral("%1: %2 frames in %3 s at %4 Hz | frame gap median %5 ms, p95 %6, p99 %7, worst %8 | missed %9 percent | "
		"C++ geometry/palette: %10 calls, %11 ms average, %12 ms worst")
		.arg(name, frames.value(QStringLiteral("frames")).toString(), number(frames.value(QStringLiteral("seconds")), 2),
			number(frames.value(QStringLiteral("refreshHz")), 1), number(frames.value(QStringLiteral("medianMs")), 2),
			number(frames.value(QStringLiteral("p95Ms")), 2), number(frames.value(QStringLiteral("p99Ms")), 2),
			number(frames.value(QStringLiteral("maxMs")), 2))
		.arg(number(frames.value(QStringLiteral("missedShare")).toDouble() * kPercent, 2),
			work.value(QStringLiteral("calls")).toString(), number(work.value(QStringLiteral("averageMs")), 3),
			number(work.value(QStringLiteral("maxMs")), 3)));
}

void TestLog::finish()
{
	QFile logFile(m_outputFolder.filePath(QStringLiteral("log.txt")));
	if (logFile.open(QIODevice::WriteOnly | QIODevice::Truncate))
		logFile.write(m_lines.join(QLatin1Char('\n')).toUtf8() + '\n');
	QCoreApplication::quit();
}
