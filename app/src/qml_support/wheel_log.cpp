#include "wheel_log.h"

#include <QDir>
#include <QStandardPaths>
#include <QTextStream>

namespace {
// The environment variable that turns the log on, and the value that asks for the default file.
constexpr char kLogVariable[] = "ALBUM_DRIVE_WHEEL_LOG";
const QString kDefaultChoice = QStringLiteral("1");
const QString kDefaultFileName = QStringLiteral("album-drive-wheel-log.txt");
}

WheelLog::WheelLog(QObject *parent) : QObject(parent)
{
	const QString choice = qEnvironmentVariable(kLogVariable);
	if (choice.isEmpty())
		return;
	// The default file goes in the user's cache folder (not the temporary folder, which can be held in memory).
	const QString path = choice == kDefaultChoice
		? QDir(QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation)).filePath(kDefaultFileName)
		: choice;
	m_file.setFileName(path);
	if (!m_file.open(QIODevice::WriteOnly | QIODevice::Append | QIODevice::Text)) {
		qWarning("Wheel log: cannot open %s", qPrintable(path));
		return;
	}
	m_clock.start();
	qInfo("Wheel log: writing to %s", qPrintable(path));
	write(QStringLiteral("opened"));
}

void WheelLog::write(const QString &line)
{
	if (!m_file.isOpen())
		return;
	QTextStream out(&m_file);
	out << m_clock.elapsed() << ' ' << line << '\n';
	out.flush();
}
