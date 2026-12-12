// Collects the test's report, each line stamped with seconds since start: printed as it goes, written to log.txt at the end (stdout is not visible on Android).
#pragma once

#include <QDir>
#include <QElapsedTimer>
#include <QObject>
#include <QStringList>
#include <QVariantMap>

class TestLog : public QObject
{
	Q_OBJECT

public:
	explicit TestLog(const QDir &outputFolder, QObject *parent = nullptr);

	Q_INVOKABLE void line(const QString &message);
	// Writes log.txt and quits the application.
	Q_INVOKABLE void finish();

private:
	QDir m_outputFolder;
	QElapsedTimer m_clock;
	QStringList m_lines;
};
