// linux_media.LinuxMedia: shows Album Drive in the system's media controls (on Linux MPRIS on the session bus:
// Plasma's Media Player widget, GNOME's, the media keys). update() publishes what is playing; command carries the
// desktop's requests. On Android it is android_media.AndroidMedia: what is playing goes to the app's PlaybackService
// (its notification and media session, android/src/org/albumdrive) through MediaBridge, and that service's buttons come
// back as command. On other systems (built without ALBUM_DRIVE_MPRIS) it does nothing.
//
// MPRIS is a D-Bus standard: a player claims the name org.mpris.MediaPlayer2.<name> on the session bus and publishes
// two interfaces at /org/mpris/MediaPlayer2, whose properties desktops read and whose methods they call. Lengths and
// positions are in microseconds.
#pragma once

#include <QColor>
#include <QElapsedTimer>
#include <QObject>
#include <QVariantMap>

class ArtworkStore;

class DesktopMedia : public QObject
{
	Q_OBJECT

public:
	explicit DesktopMedia(ArtworkStore *artworks, QObject *parent = nullptr);
	~DesktopMedia() override;

	// Claims the MPRIS name (a second copy of the app takes the instance name the specification sets aside); false
	// where there is no bus to join.
	Q_INVOKABLE bool start();
	// Leaves the bus at once, so a restarted app gets the plain name back.
	Q_INVOKABLE void stop();
	// sync_media's state: state ("playing", "paused" or "stopped"), title, artist, album, coverKey (the album whose
	// cover is shown, through the artwork store), duration (ms), track (the file), volume (0-100) and canNext. Only
	// properties that changed are announced.
	Q_INVOKABLE void update(const QVariantMap &state);
	// The playback position (ms) as it moves: a jump rather than steady playing is announced as Seeked (on Android the
	// state is sent again, with the new position).
	Q_INVOKABLE void positionMoved(qint64 positionMs);
	// set_system_bars: on Android the status and navigation bars in the app's background colour; elsewhere nothing.
	Q_INVOKABLE void setSystemBars(const QColor &color);

	// For the adaptors.
	QVariantMap properties() const { return m_properties; }
	QVariantMap metadata() const;
	double volume() const;
	qint64 positionMs() const { return m_positionMs; }
	QString trackPath() const;
	void playPause();
	void seekBy(qint64 offsetMicroseconds);
	void setPosition(const QString &track, qint64 positionMicroseconds);
	void setVolume(double volume);

signals:
	// play, pause, next, previous, seek (value: ms), volume (value: 0-100), raise and quit.
	void command(const QString &name, qint64 value);
	void seeked(qint64 positionMicroseconds);

private:
	bool playing() const;
	bool loaded() const;
	qint64 durationMs() const;
	QVariantMap playerProperties() const;
	QString coverUrl();
	bool started() const;
#ifdef Q_OS_ANDROID
	void sendAndroidState();
	bool m_androidStarted = false;
	QString m_androidState;
	QString m_systemBars;
#endif

	ArtworkStore *m_artworks;
	QVariantMap m_state;
	QVariantMap m_properties;
	QString m_service;
	qint64 m_positionMs = 0;
	// The last position seen, when, and whether it was playing then (position_moved's last_position).
	bool m_positionSeen = false;
	qint64 m_lastPositionMs = 0;
	bool m_lastPlaying = false;
	QElapsedTimer m_sinceLastPosition;
	// The cover written out for the desktop to read (cover_file): the album it is of and the file.
	QString m_coverKey;
	QString m_coverPath;
};
