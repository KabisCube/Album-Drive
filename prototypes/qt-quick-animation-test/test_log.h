// Collects the test's report: printed as it goes, written to log.txt at the end (stdout is not visible on Android).
#pragma once

#include <QDir>
#include <QObject>
#include <QStringList>
#include <QVariantMap>

class TestLog : public QObject
{
	Q_OBJECT

public:
	explicit TestLog(const QDir &outputFolder, QObject *parent = nullptr);

	Q_INVOKABLE void line(const QString &text);
	// One scene's frame statistics (FrameMeter::end) and the C++ work it timed (CaseFactory::timing).
	Q_INVOKABLE void scene(const QString &name, const QVariantMap &frames, const QVariantMap &work);
	// Writes log.txt and quits the application.
	Q_INVOKABLE void finish();

private:
	QDir m_outputFolder;
	QStringList m_lines;
};
