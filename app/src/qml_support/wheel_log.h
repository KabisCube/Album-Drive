// A diagnostic for scrolling (the user's request): with ALBUM_DRIVE_WHEEL_LOG set, every scroll event the album grid
// gets is written to a file as one line, with what the grid did with it, so a touchpad's or a wheel's real events can
// be looked at afterwards. ALBUM_DRIVE_WHEEL_LOG=1 writes to the default file; any other value is the file's path.
#pragma once

#include <QElapsedTimer>
#include <QFile>
#include <QObject>
#include <QString>

class WheelLog : public QObject
{
	Q_OBJECT
	Q_PROPERTY(bool enabled READ enabled CONSTANT)
	Q_PROPERTY(QString path READ path CONSTANT)

public:
	explicit WheelLog(QObject *parent = nullptr);

	bool enabled() const { return m_file.isOpen(); }
	QString path() const { return m_file.fileName(); }
	// Appends the line, after the milliseconds since the log was opened.
	Q_INVOKABLE void write(const QString &line);

private:
	QFile m_file;
	QElapsedTimer m_clock;
};
