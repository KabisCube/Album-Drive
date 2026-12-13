// The C++ end of the Android media service (android/src/org/albumdrive/mediakeystest/MediaService.java),
// as in qt-audio-android-test:
// starts and stops the foreground service, publishes what is playing, and turns the service's lock screen,
// notification, media button, headphone, screen and audio focus events into the command signal. Does nothing on other platforms.
#pragma once

#include <QObject>
#include <QString>

class MediaSession : public QObject
{
	Q_OBJECT

public:
	explicit MediaSession(QObject *parent = nullptr);
	~MediaSession() override;

	void start();
	void stop();
	void update(const QString &title, bool playing, qint64 positionMs, qint64 durationMs);
	// Asks Android to let the app post notifications (a runtime permission since Android 13), so the media
	// notification can show. Shows the system's permission dialog if it has not been answered yet.
	void requestNotificationPermission();

signals:
	// play, pause, stop, next, previous, fast-forward, rewind, seek:<ms>, button:<key event>, noisy,
	// screen:<on|off>, focus:<change>, focus-request:<result>, service:started, service:stopped
	void command(const QString &command);
};
