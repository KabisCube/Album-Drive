#include "media_keys_test.h"

#include "media_session.h"

#include <QGuiApplication>
#include <QKeySequence>
#include <QTextStream>
#include <QUrl>

namespace {
constexpr double kMillisecondsPerSecond = 1000.0;
constexpr int kSecondsDecimals = 2;
constexpr int kRecentLineCount = 18;   // lines kept on screen; the file and logcat keep all
constexpr float kQuietVolume = 0.3f;   // the track is a beeping tone: audible, not loud
const QString kButtonPrefix = QStringLiteral("button:");
const QString kForwardedPrefix = QStringLiteral("forwarded:");

QString applicationStateName(Qt::ApplicationState state)
{
	switch (state) {
	case Qt::ApplicationActive: return QStringLiteral("active (in front)");
	case Qt::ApplicationInactive: return QStringLiteral("inactive");
	case Qt::ApplicationHidden: return QStringLiteral("hidden (in the background)");
	case Qt::ApplicationSuspended: return QStringLiteral("suspended");
	}
	return QStringLiteral("unknown");
}
} // namespace

MediaKeysTest::MediaKeysTest(const QString &trackPath, const QString &logPath, bool acceptQtKeys, bool forwardMediaKeys,
	MediaSession *session, QObject *parent)
	: QObject(parent), m_session(session), m_logFile(logPath), m_acceptQtKeys(acceptQtKeys), m_forwardMediaKeys(forwardMediaKeys)
{
	m_clock.start();
	if (!m_logFile.open(QIODevice::WriteOnly | QIODevice::Truncate | QIODevice::Text))
		qWarning("MEDIAKEYS cannot write %s", qPrintable(logPath));
	m_player.setAudioOutput(&m_output);
	m_output.setVolume(kQuietVolume);
	m_player.setLoops(QMediaPlayer::Infinite);
	m_player.setSource(QUrl::fromLocalFile(trackPath));
	connect(&m_player, &QMediaPlayer::playbackStateChanged, this, [this](QMediaPlayer::PlaybackState state) {
		line(QStringLiteral("player: %1").arg(state == QMediaPlayer::PlayingState ? QStringLiteral("playing")
			: state == QMediaPlayer::PausedState ? QStringLiteral("paused") : QStringLiteral("stopped")));
		publish();
		emit playingChanged();
	});
	connect(&m_player, &QMediaPlayer::errorOccurred, this, [this](QMediaPlayer::Error, const QString &message) {
		line(QStringLiteral("FAIL player error: %1").arg(message));
	});
	connect(m_session, &MediaSession::command, this, &MediaKeysTest::handleCommand);
	connect(qGuiApp, &QGuiApplication::applicationStateChanged, this, [this](Qt::ApplicationState state) {
		line(QStringLiteral("app: %1").arg(applicationStateName(state)));
	});
}

bool MediaKeysTest::playing() const
{
	return m_player.playbackState() == QMediaPlayer::PlayingState;
}

void MediaKeysTest::start()
{
	line(QStringLiteral("Qt key events are %1 (option keys=accept to accept them); media keys %2 (option keys=forward)")
		.arg(m_acceptQtKeys ? QStringLiteral("accepted") : QStringLiteral("passed on"),
			m_forwardMediaKeys ? QStringLiteral("go from the window straight to the session") : QStringLiteral("go to Qt while the app is in front")));
	m_session->start();
	m_player.play();
}

void MediaKeysTest::line(const QString &message)
{
	const QString text = QStringLiteral("[%1 s] %2").arg(m_clock.elapsed() / kMillisecondsPerSecond, 0, 'f', kSecondsDecimals).arg(message);
	qInfo().noquote() << "MEDIAKEYS" << text;
	if (m_logFile.isOpen()) {
		QTextStream(&m_logFile) << text << '\n';
		m_logFile.flush();
	}
	m_recentLines.append(text);
	while (m_recentLines.size() > kRecentLineCount)
		m_recentLines.removeFirst();
	emit linesChanged();
}

void MediaKeysTest::qtKey(int key, bool pressed, bool autoRepeat)
{
	if (pressed)
		++m_qtKeyEvents;
	emit countsChanged();
	line(QStringLiteral("qt key: %1 (0x%2) %3%4%5").arg(QKeySequence(key).toString(), QString::number(key, 16),
		pressed ? QStringLiteral("press") : QStringLiteral("release"), autoRepeat ? QStringLiteral(" repeat") : QString(),
		m_acceptQtKeys ? QStringLiteral(", accepted") : QStringLiteral(", passed on")));
}

void MediaKeysTest::togglePlay()
{
	playing() ? m_player.pause() : m_player.play();
}

void MediaKeysTest::changeTrack(int step)
{
	m_trackNumber += step;
	emit trackNumberChanged();
	m_player.setPosition(0);
	publish();
}

void MediaKeysTest::handleCommand(const QString &command)
{
	if (command.startsWith(kButtonPrefix)) {
		++m_buttonEvents;
		emit countsChanged();
		line(QStringLiteral("button: %1").arg(command.mid(kButtonPrefix.size())));
		return;
	}
	if (command.startsWith(kForwardedPrefix)) {
		line(QStringLiteral("forwarded to the session: %1").arg(command.mid(kForwardedPrefix.size())));
		return;
	}
	const bool isSessionCommand = command == QLatin1String("play") || command == QLatin1String("pause")
		|| command == QLatin1String("stop") || command == QLatin1String("next") || command == QLatin1String("previous")
		|| command == QLatin1String("fast-forward") || command == QLatin1String("rewind") || command.startsWith(QLatin1String("seek:"));
	if (isSessionCommand) {
		++m_sessionCommands;
		emit countsChanged();
		line(QStringLiteral("session: %1").arg(command));
	} else {
		line(QStringLiteral("system: %1").arg(command));
	}
	if (command == QLatin1String("play"))
		m_player.play();
	else if (command == QLatin1String("pause") || command == QLatin1String("stop") || command == QLatin1String("noisy"))
		m_player.pause();
	else if (command == QLatin1String("next"))
		changeTrack(1);
	else if (command == QLatin1String("previous"))
		changeTrack(-1);
	else if (command.startsWith(QLatin1String("seek:")))
		m_player.setPosition(command.mid(QStringLiteral("seek:").size()).toLongLong());
}

void MediaKeysTest::publish()
{
	m_session->update(QStringLiteral("Track %1").arg(m_trackNumber), playing(), m_player.position(), m_player.duration());
}
