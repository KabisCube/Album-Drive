#include "playback.h"

#include "audio_devices.h"

#include <QDebug>
#include <QMetaEnum>
#include <QTimer>
#include <QUrl>

#include <algorithm>

namespace {
// PlayerWindow.previous_track: past this point Previous restarts the track instead of going back one.
constexpr qint64 kRestartTrackAfterMs = 3000;
// PlayerWindow.playback_error: a damaged frame mid-track is reported only if playback is still stuck this long after.
constexpr int kPlaybackStallMs = 1500;
}

Playback::Playback(QObject *parent)
	: QObject(parent)
{
	m_output.setDevice(selectedAudioOutput(m_outputDevice));
	m_player.setAudioOutput(&m_output);
	// PlayerWindow: the system's outputs changing (one plugged in or taken away) moves the music too.
	connect(&m_devices, &QMediaDevices::audioOutputsChanged, this, &Playback::updateOutput, Qt::QueuedConnection);
	connect(&m_player, &QMediaPlayer::playbackStateChanged, this, &Playback::playingChanged);
	connect(&m_player, &QMediaPlayer::positionChanged, this, &Playback::positionChanged);
	connect(&m_player, &QMediaPlayer::durationChanged, this, &Playback::durationChanged);
	connect(&m_output, &QAudioOutput::volumeChanged, this, &Playback::volumeChanged);
	connect(&m_player, &QMediaPlayer::seekableChanged, this, &Playback::seekableChanged);
	connect(&m_player, &QMediaPlayer::mediaStatusChanged, this, [this](QMediaPlayer::MediaStatus status) {
		if ((status == QMediaPlayer::LoadedMedia || status == QMediaPlayer::BufferedMedia) && m_pendingPositionMs >= 0) {
			const qint64 lastMs = m_player.duration() - 1;
			m_player.setPosition(lastMs >= 0 ? std::min(m_pendingPositionMs, lastMs) : m_pendingPositionMs);
			m_pendingPositionMs = -1;
		}
		if (status != QMediaPlayer::EndOfMedia)
			return;
		if (m_trackIndex + 1 < tracks().size())
			play(m_trackIndex + 1);
		else
			emit albumEnded(true);
	});
	// PlayerWindow.playback_error: logged, and shown unless it is a damaged frame the player skips while playing on.
	connect(&m_player, &QMediaPlayer::errorOccurred, this, [this](QMediaPlayer::Error error, const QString &message) {
		qWarning().noquote() << "Playback error" << QMetaEnum::fromType<QMediaPlayer::Error>().valueToKey(error)
			<< "for" << m_player.source().toDisplayString() << ":" << message;
		if (error == QMediaPlayer::FormatError && m_player.playbackState() == QMediaPlayer::PlayingState
				&& m_player.position() > 0) {
			// report_playback_stall: still the same track, at the same place, and meant to be playing.
			const QUrl source = m_player.source();
			const qint64 position = m_player.position();
			QTimer::singleShot(kPlaybackStallMs, this, [this, source, position, message] {
				if (m_player.source() == source && m_player.position() == position
						&& m_player.playbackState() == QMediaPlayer::PlayingState)
					emit playbackError(message);
			});
			return;
		}
		emit playbackError(message);
	});
}

void Playback::setOutputDevice(const QString &outputDevice)
{
	if (outputDevice == m_outputDevice)
		return;
	m_outputDevice = outputDevice;
	emit outputDeviceChanged();
	updateOutput();
}

void Playback::updateOutput()
{
	const QAudioDevice device = selectedAudioOutput(m_outputDevice);
	if (device != m_output.device())
		m_output.setDevice(device);
}

QVariantMap Playback::currentOutput() const
{
	const QAudioDevice device = m_output.device();
	return {{QStringLiteral("id"), QString::fromLatin1(device.id().toHex())},
		{QStringLiteral("label"), device.description()}};
}

QVariantMap Playback::album() const
{
	return m_album;
}

bool Playback::seekable() const
{
	return m_player.isSeekable();
}

int Playback::trackIndex() const
{
	return m_trackIndex;
}

QString Playback::trackTitle() const
{
	const QVariantList list = tracks();
	return m_trackIndex >= 0 && m_trackIndex < list.size() ? list.at(m_trackIndex).toMap().value(QStringLiteral("title")).toString() : QString();
}

bool Playback::playing() const
{
	return m_player.playbackState() == QMediaPlayer::PlayingState;
}

qint64 Playback::positionMs() const
{
	return m_player.position();
}

qint64 Playback::durationMs() const
{
	return m_player.duration();
}

qreal Playback::volume() const
{
	return m_output.volume();
}

void Playback::setVolume(qreal volume)
{
	m_output.setVolume(float(volume));
}

QVariantList Playback::tracks() const
{
	return m_album.value(QStringLiteral("tracks")).toList();
}

void Playback::playAlbum(const QVariantMap &album, int trackIndex)
{
	const bool sameAlbum = m_album.value(QStringLiteral("key")) == album.value(QStringLiteral("key"));
	m_album = album;
	if (!sameAlbum)
		emit albumChanged();
	play(trackIndex);
}

void Playback::cueAlbum(const QVariantMap &album, int trackIndex, qint64 positionMs)
{
	const QVariantList list = album.value(QStringLiteral("tracks")).toList();
	if (trackIndex < 0 || trackIndex >= list.size())
		return;
	const bool sameAlbum = m_album.value(QStringLiteral("key")) == album.value(QStringLiteral("key"));
	m_album = album;
	if (!sameAlbum)
		emit albumChanged();
	m_trackIndex = trackIndex;
	m_pendingPositionMs = std::max<qint64>(0, positionMs);
	m_player.setSource(QUrl::fromLocalFile(list.at(trackIndex).toMap().value(QStringLiteral("path")).toString()));
	emit trackChanged();
	emit trackStarted();
}

qint64 Playback::savedPositionMs() const
{
	return m_pendingPositionMs >= 0 ? m_pendingPositionMs : m_player.position();
}

void Playback::play(int trackIndex)
{
	const QVariantList list = tracks();
	if (trackIndex < 0 || trackIndex >= list.size()) {
		m_player.stop();
		return;
	}
	m_trackIndex = trackIndex;
	m_pendingPositionMs = -1;
	m_player.setSource(QUrl::fromLocalFile(list.at(trackIndex).toMap().value(QStringLiteral("path")).toString()));
	m_player.play();
	emit trackChanged();
	emit trackStarted();
}

void Playback::togglePlay()
{
	if (m_trackIndex < 0)
		return;
	if (playing())
		m_player.pause();
	else
		m_player.play();
}

void Playback::pause()
{
	m_player.pause();
}

void Playback::resume()
{
	if (m_trackIndex >= 0)
		m_player.play();
}

void Playback::next()
{
	if (m_trackIndex + 1 < tracks().size())
		play(m_trackIndex + 1);
	else
		emit albumEnded(false);
}

void Playback::finish()
{
	m_player.stop();
	m_player.setSource(QUrl());
	m_album.clear();
	m_trackIndex = -1;
	emit albumChanged();
	emit trackChanged();
	emit stopped();
}

void Playback::previous()
{
	if (m_player.position() > kRestartTrackAfterMs || m_trackIndex <= 0)
		m_player.setPosition(0);
	else
		play(m_trackIndex - 1);
}

void Playback::seek(qint64 positionMs)
{
	m_player.setPosition(positionMs);
}

void Playback::releaseForSave(const QStringList &paths)
{
	m_releasedPath.clear();
	const QVariantList list = tracks();
	if (m_trackIndex < 0 || m_trackIndex >= list.size() || m_player.source().isEmpty())
		return;
	const QString path = list.at(m_trackIndex).toMap().value(QStringLiteral("path")).toString();
	if (!paths.contains(path))
		return;
	m_releasedPath = path;
	m_releasedPositionMs = m_player.position();
	m_releasedPlaying = playing();
	m_player.pause();
	m_player.setSource(QUrl());
}

void Playback::resumeAfterSave()
{
	const QString path = m_releasedPath;
	m_releasedPath.clear();
	const QVariantList list = tracks();
	if (path.isEmpty() || m_trackIndex < 0 || m_trackIndex >= list.size()
		|| list.at(m_trackIndex).toMap().value(QStringLiteral("path")).toString() != path)
		return;
	m_pendingPositionMs = m_releasedPositionMs;
	m_player.setSource(QUrl::fromLocalFile(path));
	if (m_releasedPlaying)
		m_player.play();
}

void Playback::updateAlbum(const QVariantMap &album)
{
	if (album.isEmpty() || album.value(QStringLiteral("key")) != m_album.value(QStringLiteral("key")))
		return;
	const QVariantList list = tracks();
	const QString currentPath = m_trackIndex >= 0 && m_trackIndex < list.size()
		? list.at(m_trackIndex).toMap().value(QStringLiteral("path")).toString() : QString();
	m_album = album;
	const QVariantList updated = tracks();
	for (int index = 0; index < updated.size(); ++index)
		if (updated.at(index).toMap().value(QStringLiteral("path")).toString() == currentPath)
			m_trackIndex = index;
	emit albumChanged();
	emit trackChanged();
}
