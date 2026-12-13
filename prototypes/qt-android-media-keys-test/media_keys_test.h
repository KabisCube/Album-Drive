// The media keys test: plays a looping track through Qt Multimedia (Android sends media buttons to the app
// that last played audio), keeps the MediaSession's state in step with the player, applies the session's
// commands (play, pause, next, previous, ...), and logs every way a button press reaches the app:
//   "button"  the raw media button event the MediaSession got (key, down/up, repeat, device)
//   "session" the command MediaSession made of it (onPlay, onPause, onSkipToNext, ...)
//   "qt key"  a key event Qt delivered to the window (only while the app is in front)
//   "forwarded to the session"  with keys=forward: a media key the window got, sent to the session instead of Qt
// One physical press should give one "session" command. A "qt key" for the same press as well would be the
// double count to avoid (the window and the session both acting on it).
// Each line goes to the screen, to logcat (tag "default", prefixed "MEDIAKEYS"), and to log.txt in the app's
// external files folder (adb pull /sdcard/Android/data/org.albumdrive.mediakeystest/files/log.txt).
#pragma once

#include <QAudioOutput>
#include <QElapsedTimer>
#include <QFile>
#include <QMediaPlayer>
#include <QObject>
#include <QStringList>

class MediaSession;

class MediaKeysTest : public QObject
{
	Q_OBJECT
	Q_PROPERTY(QStringList recentLines READ recentLines NOTIFY linesChanged)
	Q_PROPERTY(bool playing READ playing NOTIFY playingChanged)
	Q_PROPERTY(bool acceptQtKeys READ acceptQtKeys CONSTANT)
	Q_PROPERTY(int buttonEvents READ buttonEvents NOTIFY countsChanged)
	Q_PROPERTY(int sessionCommands READ sessionCommands NOTIFY countsChanged)
	Q_PROPERTY(int qtKeyEvents READ qtKeyEvents NOTIFY countsChanged)
	Q_PROPERTY(int trackNumber READ trackNumber NOTIFY trackNumberChanged)

public:
	MediaKeysTest(const QString &trackPath, const QString &logPath, bool acceptQtKeys, bool forwardMediaKeys,
		MediaSession *session, QObject *parent = nullptr);

	QStringList recentLines() const { return m_recentLines; }
	bool playing() const;
	bool acceptQtKeys() const { return m_acceptQtKeys; }
	int buttonEvents() const { return m_buttonEvents; }
	int sessionCommands() const { return m_sessionCommands; }
	int qtKeyEvents() const { return m_qtKeyEvents; }
	int trackNumber() const { return m_trackNumber; }

	void start();
	Q_INVOKABLE void line(const QString &message);
	// From the window's Keys handler: every key press and release Qt delivers.
	Q_INVOKABLE void qtKey(int key, bool pressed, bool autoRepeat);
	Q_INVOKABLE void togglePlay();

signals:
	void linesChanged();
	void playingChanged();
	void countsChanged();
	void trackNumberChanged();

private:
	void handleCommand(const QString &command);
	void publish();
	void changeTrack(int step);

	QMediaPlayer m_player;
	QAudioOutput m_output;
	MediaSession *m_session;
	QElapsedTimer m_clock;
	QFile m_logFile;
	QStringList m_recentLines;
	bool m_acceptQtKeys;
	bool m_forwardMediaKeys;  // done in Java (MediaKeysActivity); kept here for the log
	int m_buttonEvents = 0;
	int m_sessionCommands = 0;
	int m_qtKeyEvents = 0;
	// The track is the same file each time; next and previous only change this number, so they show on screen.
	int m_trackNumber = 1;
};
