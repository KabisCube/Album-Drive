#include "track_player.h"

#include "media_session.h"
#include "test_log.h"

#include <algorithm>
#include <QFileInfo>
#include <QMetaEnum>
#include <QtMultimedia/private/qplatformmediaintegration_p.h>

namespace {
constexpr int kFormatPlayMs = 3000;          // how long each format plays before it is judged
constexpr qint64 kMinimumProgressMs = 2000;  // ... and how far it must have moved by then to count as playing
constexpr int kProgressLogMs = 5000;         // background test: how often progress is logged
constexpr qint64 kStallToleranceMs = 500;    // progress this far behind the clock over one interval is reported as a stall
constexpr int kClickIntervalMs = 2000;       // effects: a click this often, like a busy user pressing buttons
constexpr float kMusicVolume = 0.5f;
constexpr float kClickVolume = 0.5f;

template<typename Enum>
QString enumName(Enum value)
{
	return QString::fromLatin1(QMetaEnum::fromType<Enum>().valueToKey(int(value)));
}
} // namespace

TrackPlayer::TrackPlayer(const QStringList &tracks, const QUrl &clickSound, TestLog *log, MediaSession *session, QObject *parent)
	: QObject(parent), m_tracks(tracks), m_log(log), m_session(session)
{
	m_player.setAudioOutput(&m_output);
	m_output.setVolume(kMusicVolume);
	m_click.setSource(clickSound);
	m_click.setVolume(kClickVolume);

	connect(&m_player, &QMediaPlayer::positionChanged, this, &TrackPlayer::changed);
	connect(&m_player, &QMediaPlayer::durationChanged, this, &TrackPlayer::changed);
	connect(&m_player, &QMediaPlayer::playbackStateChanged, this, [this](QMediaPlayer::PlaybackState state) {
		m_log->line(QStringLiteral("player state: %1").arg(enumName(state)));
		publish();
		emit changed();
	});
	connect(&m_player, &QMediaPlayer::mediaStatusChanged, this, [this](QMediaPlayer::MediaStatus status) {
		m_log->line(QStringLiteral("media status: %1 at %2 ms of %3 ms").arg(enumName(status)).arg(m_player.position()).arg(m_player.duration()));
		if (status == QMediaPlayer::EndOfMedia && m_formatIndex < 0)
			next();
	});
	connect(&m_player, &QMediaPlayer::errorOccurred, this, [this](QMediaPlayer::Error error, const QString &text) {
		m_log->line(QStringLiteral("player error: %1: %2").arg(enumName(error), text));
	});
	connect(&m_click, &QSoundEffect::statusChanged, this, [this]() {
		m_log->line(QStringLiteral("click sound status: %1").arg(enumName(m_click.status())));
	});
	connect(m_session, &MediaSession::command, this, &TrackPlayer::handleCommand);

	m_formatTimer.setSingleShot(true);
	connect(&m_formatTimer, &QTimer::timeout, this, &TrackPlayer::checkCurrentFormat);
	m_progressTimer.setInterval(kProgressLogMs);
	connect(&m_progressTimer, &QTimer::timeout, this, &TrackPlayer::logProgress);
	m_clickTimer.setInterval(kClickIntervalMs);
	connect(&m_clickTimer, &QTimer::timeout, this, [this]() {
		m_click.play();
		m_clicksPlayed += 1;
	});
}

QString TrackPlayer::title() const
{
	return m_current >= 0 ? QFileInfo(m_tracks.at(m_current)).fileName() : QString();
}

bool TrackPlayer::playing() const
{
	return m_player.playbackState() == QMediaPlayer::PlayingState;
}

qint64 TrackPlayer::positionMs() const
{
	return m_player.position();
}

qint64 TrackPlayer::durationMs() const
{
	return m_player.duration();
}

QString TrackPlayer::backend() const
{
	// Qt's private media integration names the decoding backend and the audio output backend.
	QPlatformMediaIntegration *integration = QPlatformMediaIntegration::instance();
	return QStringLiteral("%1 (audio output: %2)").arg(integration ? QString(integration->name()) : QStringLiteral("none"),
		QString(QPlatformMediaIntegration::audioBackendName()));
}

void TrackPlayer::load(int index)
{
	m_current = (index + m_tracks.size()) % m_tracks.size();
	m_player.setSource(QUrl::fromLocalFile(m_tracks.at(m_current)));
	emit changed();
}

void TrackPlayer::togglePlay()
{
	if (m_current < 0)
		load(0);
	playing() ? m_player.pause() : m_player.play();
}

void TrackPlayer::seekToShare(double share)
{
	const qint64 target = qint64(m_player.duration() * share);
	m_log->line(QStringLiteral("seek to %1 ms").arg(target));
	m_player.setPosition(target);
}

void TrackPlayer::seekBeforeEnd(qint64 milliseconds)
{
	const qint64 target = std::max<qint64>(0, m_player.duration() - milliseconds);
	m_log->line(QStringLiteral("seek to %1 ms").arg(target));
	m_player.setPosition(target);
}

void TrackPlayer::next()
{
	load(m_current + 1);
	m_player.play();
}

void TrackPlayer::previous()
{
	load(m_current - 1);
	m_player.play();
}

void TrackPlayer::publish()
{
	m_session->update(title(), playing(), m_player.position(), m_player.duration());
}

void TrackPlayer::handleCommand(const QString &command)
{
	m_log->line(QStringLiteral("media session: %1").arg(command));
	if (command == QLatin1String("play"))
		m_player.play();
	else if (command == QLatin1String("pause") || command == QLatin1String("noisy"))
		m_player.pause();
	else if (command == QLatin1String("next"))
		next();
	else if (command == QLatin1String("previous"))
		previous();
	else if (command.startsWith(QLatin1String("seek:")))
		m_player.setPosition(command.mid(int(qstrlen("seek:"))).toLongLong());
	publish();
}

void TrackPlayer::runFormatCheck()
{
	m_log->line(QStringLiteral("backend: %1").arg(backend()));
	for (const QString &track : m_tracks)
		if (QFileInfo(track).fileName().startsWith(QLatin1String("format-")))
			m_formatTracks.append(track);
	m_formatIndex = 0;
	m_formatFailures = 0;
	m_player.setSource(QUrl::fromLocalFile(m_formatTracks.at(m_formatIndex)));
	m_player.play();
	m_formatTimer.start(kFormatPlayMs);
}

void TrackPlayer::checkCurrentFormat()
{
	const QString name = QFileInfo(m_formatTracks.at(m_formatIndex)).fileName();
	const qint64 position = m_player.position();
	const bool played = m_player.error() == QMediaPlayer::NoError && position >= kMinimumProgressMs;
	m_formatFailures += played ? 0 : 1;
	m_log->line(QStringLiteral("%1 %2: status %3, position %4 ms after %5 ms, duration %6 ms, error %7")
		.arg(played ? QStringLiteral("PASS") : QStringLiteral("FAIL"), name, enumName(m_player.mediaStatus()))
		.arg(position).arg(kFormatPlayMs).arg(m_player.duration())
		.arg(m_player.error() == QMediaPlayer::NoError ? QStringLiteral("none") : m_player.errorString()));
	m_formatIndex += 1;
	if (m_formatIndex >= m_formatTracks.size()) {
		m_player.stop();
		m_log->line(QStringLiteral("formats: %1 of %2 played").arg(m_formatTracks.size() - m_formatFailures).arg(m_formatTracks.size()));
		m_formatIndex = -1;
		emit formatCheckFinished();
		return;
	}
	m_player.setSource(QUrl::fromLocalFile(m_formatTracks.at(m_formatIndex)));
	m_player.play();
	m_formatTimer.start(kFormatPlayMs);
}

void TrackPlayer::runBackgroundTest(bool withEffects)
{
	m_log->line(QStringLiteral("backend: %1").arg(backend()));
	int longTrack = 0;
	for (int index = 0; index < m_tracks.size(); ++index)
		if (QFileInfo(m_tracks.at(index)).fileName().startsWith(QLatin1String("background-")))
			longTrack = index;
	m_session->start();
	load(longTrack);
	m_player.play();
	m_progressClock.start();
	m_lastClockMs = 0;
	m_lastPositionMs = 0;
	m_progressTimer.start();
	if (withEffects)
		m_clickTimer.start();
	m_log->line(QStringLiteral("background test: playing %1; progress is logged every %2 s").arg(title()).arg(kProgressLogMs / 1000));
}

void TrackPlayer::logProgress()
{
	const qint64 clockMs = m_progressClock.elapsed();
	const qint64 positionMs = m_player.position();
	const qint64 clockStep = clockMs - m_lastClockMs;
	const qint64 positionStep = positionMs - m_lastPositionMs;
	// While playing, position should move as fast as the clock; much less means playback stalled in between.
	const bool stalled = playing() && clockStep - positionStep > kStallToleranceMs;
	m_log->line(QStringLiteral("progress: position %1 ms (+%2 over %3 ms of clock)%4, state %5, clicks played %6")
		.arg(positionMs).arg(positionStep).arg(clockStep)
		.arg(stalled ? QStringLiteral(" STALL") : QString())
		.arg(enumName(m_player.playbackState())).arg(m_clicksPlayed));
	m_lastClockMs = clockMs;
	m_lastPositionMs = positionMs;
	publish();
}
