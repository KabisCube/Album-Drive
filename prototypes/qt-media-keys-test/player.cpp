#include "player.h"

#include "media_controls.h"

#include <QFileInfo>
#include <QGuiApplication>
#include <QImage>
#include <QKeyEvent>
#include <QMediaMetaData>
#include <QTime>
#include <QUrl>

#include <cstdlib>

namespace {
constexpr int kMaxEvents = 12;
constexpr qint64 kTimelineUpdateMs = 1000;
constexpr qint64 kRestartTrackAfterMs = 3000;  // "previous" restarts the track past this point, like most players
}

Player::Player(const QStringList &files, MediaControls *controls, bool muted, QObject *parent)
	: QObject(parent)
	, m_files(files)
	, m_controls(controls)
{
	m_output.setMuted(muted);
	m_player.setAudioOutput(&m_output);
	connect(&m_player, &QMediaPlayer::playbackStateChanged, this, [this]() {
		m_controls->setPlaying(isPlaying());
		emit playingChanged();
	});
	connect(&m_player, &QMediaPlayer::metaDataChanged, this, &Player::updateTrackDetails);
	connect(&m_player, &QMediaPlayer::durationChanged, this, [this]() { m_controls->setTimeline(position(), m_player.duration()); });
	connect(&m_player, &QMediaPlayer::positionChanged, this, [this](qint64 position) {
		if (std::abs(position - m_lastTimelinePosition) >= kTimelineUpdateMs) {
			m_lastTimelinePosition = position;
			m_controls->setTimeline(position, m_player.duration());
		}
		emit positionChanged();
	});
	connect(&m_player, &QMediaPlayer::mediaStatusChanged, this, [this](QMediaPlayer::MediaStatus status) {
		if (status == QMediaPlayer::EndOfMedia)
			next();
	});
	connect(controls, &MediaControls::playRequested, this, [this]() { noteEvent(QStringLiteral("media controls"), QStringLiteral("play")); play(); });
	connect(controls, &MediaControls::pauseRequested, this, [this]() { noteEvent(QStringLiteral("media controls"), QStringLiteral("pause")); pause(); });
	connect(controls, &MediaControls::stopRequested, this, [this]() { noteEvent(QStringLiteral("media controls"), QStringLiteral("stop")); pause(); });
	connect(controls, &MediaControls::nextRequested, this, [this]() { noteEvent(QStringLiteral("media controls"), QStringLiteral("next")); next(); });
	connect(controls, &MediaControls::previousRequested, this, [this]() { noteEvent(QStringLiteral("media controls"), QStringLiteral("previous")); previous(); });
	connect(controls, &MediaControls::seekRequested, this, [this](qint64 positionMs) {
		noteEvent(QStringLiteral("media controls"), QStringLiteral("seek to %1 s").arg(positionMs / 1000.0, 0, 'f', 1));
		seek(positionMs);
	});
	qApp->installEventFilter(this);
	load(0);
}

// Logs Qt's own media key events (sent while the window is in front) without acting on them, to see whether a key
// would reach the player twice: once from Qt and once from the media controls.
bool Player::eventFilter(QObject *watched, QEvent *event)
{
	if (event->type() == QEvent::KeyPress && watched->isWindowType()) {
		const auto *key = static_cast<QKeyEvent *>(event);
		static const QHash<int, QString> mediaKeys = {
			{Qt::Key_MediaPlay, QStringLiteral("play")}, {Qt::Key_MediaPause, QStringLiteral("pause")},
			{Qt::Key_MediaTogglePlayPause, QStringLiteral("play/pause")}, {Qt::Key_MediaStop, QStringLiteral("stop")},
			{Qt::Key_MediaNext, QStringLiteral("next")}, {Qt::Key_MediaPrevious, QStringLiteral("previous")},
		};
		if (mediaKeys.contains(key->key()))
			noteEvent(QStringLiteral("Qt key event"), mediaKeys.value(key->key()));
	}
	return QObject::eventFilter(watched, event);
}

QString Player::title() const { return m_title; }
QString Player::artist() const { return m_artist; }
QString Player::album() const { return m_album; }
int Player::trackIndex() const { return m_index; }
int Player::trackCount() const { return int(m_files.size()); }
bool Player::isPlaying() const { return m_player.playbackState() == QMediaPlayer::PlayingState; }
qint64 Player::position() const { return m_player.position(); }
QStringList Player::events() const { return m_events; }

void Player::play() { m_player.play(); }
void Player::pause() { m_player.pause(); }

void Player::next()
{
	const bool wasPlaying = isPlaying();
	load((m_index + 1) % trackCount());
	if (wasPlaying)
		m_player.play();
}

void Player::previous()
{
	const bool wasPlaying = isPlaying();
	if (m_player.position() > kRestartTrackAfterMs)
		m_player.setPosition(0);
	else
		load((m_index + trackCount() - 1) % trackCount());
	if (wasPlaying)
		m_player.play();
}

void Player::seek(qint64 positionMs)
{
	m_player.setPosition(positionMs);
	m_lastTimelinePosition = positionMs;
	m_controls->setTimeline(positionMs, m_player.duration());
}

void Player::load(int index)
{
	m_index = index;
	m_player.setSource(QUrl::fromLocalFile(m_files.at(index)));
	updateTrackDetails();
}

void Player::updateTrackDetails()
{
	const QMediaMetaData data = m_player.metaData();
	m_title = data.stringValue(QMediaMetaData::Title);
	if (m_title.isEmpty())
		m_title = QFileInfo(m_files.at(m_index)).completeBaseName();
	m_artist = data.stringValue(QMediaMetaData::ContributingArtist);
	if (m_artist.isEmpty())
		m_artist = data.stringValue(QMediaMetaData::AlbumArtist);
	m_album = data.stringValue(QMediaMetaData::AlbumTitle);
	QImage cover = data.value(QMediaMetaData::CoverArtImage).value<QImage>();
	if (cover.isNull())
		cover = data.value(QMediaMetaData::ThumbnailImage).value<QImage>();
	m_controls->setTrack(m_title, m_artist, m_album, cover);
	emit trackChanged();
}

void Player::noteEvent(const QString &source, const QString &action)
{
	const bool inFront = QGuiApplication::applicationState() == Qt::ApplicationActive;
	m_events.prepend(QStringLiteral("%1  %2: %3 (window %4)").arg(QTime::currentTime().toString(QStringLiteral("HH:mm:ss")),
		source, action, inFront ? QStringLiteral("in front") : QStringLiteral("in the background")));
	if (m_events.size() > kMaxEvents)
		m_events.removeLast();
	emit eventsChanged();
}
