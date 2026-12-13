// Plays the test tracks with QMediaPlayer (Qt Multimedia, C++) and runs the audio checks:
//  formats:    plays each format file for a few seconds and reports whether it loaded, played and how long it is
//  background: plays the long track and logs, every few seconds, how far playback moved against the clock, so a
//              stall while the screen is off shows up; lock screen and notification buttons are logged and obeyed
//  effects:    while music plays, also plays a short QSoundEffect click now and then, like the app's button sounds
#pragma once

#include <QAudioOutput>
#include <QElapsedTimer>
#include <QMediaPlayer>
#include <QObject>
#include <QSoundEffect>
#include <QStringList>
#include <QTimer>
#include <QUrl>

class MediaSession;
class TestLog;

class TrackPlayer : public QObject
{
	Q_OBJECT
	Q_PROPERTY(QString title READ title NOTIFY changed)
	Q_PROPERTY(bool playing READ playing NOTIFY changed)
	Q_PROPERTY(qint64 positionMs READ positionMs NOTIFY changed)
	Q_PROPERTY(qint64 durationMs READ durationMs NOTIFY changed)
	Q_PROPERTY(QString backend READ backend CONSTANT)

public:
	// tracks: local files; the format check plays those named format-*, the background test the one named background-*.
	TrackPlayer(const QStringList &tracks, const QUrl &clickSound, TestLog *log, MediaSession *session, QObject *parent = nullptr);

	QString title() const;
	bool playing() const;
	qint64 positionMs() const;
	qint64 durationMs() const;
	QString backend() const;

	Q_INVOKABLE void togglePlay();
	Q_INVOKABLE void seekToShare(double share);
	Q_INVOKABLE void seekBeforeEnd(qint64 milliseconds);
	Q_INVOKABLE void next();
	Q_INVOKABLE void previous();

	void runFormatCheck();
	void runBackgroundTest(bool withEffects);

signals:
	void changed();
	void formatCheckFinished();

private:
	void load(int index);
	void checkCurrentFormat();
	void logProgress();
	void handleCommand(const QString &command);
	void publish();

	QStringList m_tracks;
	int m_current = -1;
	QMediaPlayer m_player;
	QAudioOutput m_output;
	QSoundEffect m_click;
	TestLog *m_log;
	MediaSession *m_session;

	// format check
	QStringList m_formatTracks;
	int m_formatIndex = -1;
	int m_formatFailures = 0;
	QTimer m_formatTimer;

	// background test
	QTimer m_progressTimer;
	QTimer m_clickTimer;
	QElapsedTimer m_progressClock;
	qint64 m_lastPositionMs = 0;
	qint64 m_lastClockMs = 0;
	int m_clicksPlayed = 0;
};
