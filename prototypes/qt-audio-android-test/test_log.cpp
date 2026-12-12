#include "test_log.h"

#include <QCoreApplication>
#include <QFile>
#include <QTextStream>

namespace {
constexpr double kMillisecondsPerSecond = 1000.0;
constexpr int kSecondsDecimals = 1;
}

TestLog::TestLog(const QDir &outputFolder, QObject *parent) : QObject(parent), m_outputFolder(outputFolder)
{
	m_clock.start();
}

void TestLog::line(const QString &message)
{
	const QString text = QStringLiteral("[%1 s] %2").arg(m_clock.elapsed() / kMillisecondsPerSecond, 0, 'f', kSecondsDecimals).arg(message);
	m_lines.append(text);
	QTextStream(stdout) << text << Qt::endl;
#ifdef Q_OS_ANDROID
	qInfo().noquote() << text;
#endif
}

void TestLog::finish()
{
	QFile logFile(m_outputFolder.filePath(QStringLiteral("log.txt")));
	if (logFile.open(QIODevice::WriteOnly | QIODevice::Truncate))
		logFile.write(m_lines.join(QLatin1Char('\n')).toUtf8() + '\n');
	QCoreApplication::quit();
}
