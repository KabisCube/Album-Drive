#include "recap_music.h"

#include "playback.h"

#include <QFileInfo>
#include <QUrl>

namespace {
// year_recap's FADE_IN_MS, FADE_OUT_MS and CLOSE_FADE_MS.
constexpr int kFadeInMs = 2500;
constexpr int kFadeOutMs = 600;
constexpr int kCloseFadeMs = 1500;
}  // namespace

RecapMusic::RecapMusic(Playback *host, QObject *parent)
	: QObject(parent)
	, m_host(host)
{
	m_hostFade.setDuration(kFadeInMs);
	connect(&m_hostFade, &QVariantAnimation::valueChanged, this, [this](const QVariant &value) {
		m_host->setVolume(value.toDouble());
	});
	connect(&m_hostFade, &QVariantAnimation::finished, this, &RecapMusic::hostFaded);
	m_player.setAudioOutput(&m_audio);
	connect(&m_fade, &QVariantAnimation::valueChanged, this, [this](const QVariant &value) {
		m_audio.setVolume(float(value.toDouble()));
	});
	connect(&m_fade, &QVariantAnimation::finished, this, [this] {
		std::function<void()> after = std::exchange(m_afterFade, {});
		if (after)
			after();
	});
}

void RecapMusic::begin()
{
	m_hostVolume = m_host->volume();
	m_resumeHost = false;
	m_volume = m_hostVolume;
	m_audio.setDevice(m_host->audioDevice());
	m_audio.setVolume(0);
	m_path.clear();
}

void RecapMusic::play(const QString &path)
{
	if (path.isEmpty() || path == m_path || !QFileInfo(path).isFile())
		return;
	if (m_host->playing() && !m_resumeHost) {
		m_resumeHost = true;
		fadeHost(0);
	}
	m_path = path;
	if (m_player.playbackState() == QMediaPlayer::PlayingState)
		fadeTo(0, kFadeOutMs, [this] { start(); });
	else
		start();
}

void RecapMusic::fadeHost(double volume)
{
	m_hostFade.stop();
	m_hostFade.setStartValue(m_host->volume());
	m_hostFade.setEndValue(volume);
	m_hostFade.start();
}

void RecapMusic::hostFaded()
{
	if (m_hostFade.endValue().toDouble() == 0) {
		m_host->pause();
		m_host->setVolume(m_hostVolume);
	}
}

void RecapMusic::fadeTo(double volume, int durationMs, std::function<void()> after)
{
	m_fade.stop();
	m_afterFade = std::move(after);
	m_fade.setStartValue(double(m_audio.volume()));
	m_fade.setEndValue(volume);
	m_fade.setDuration(durationMs);
	m_fade.start();
}

void RecapMusic::start()
{
	m_player.setSource(QUrl::fromLocalFile(QFileInfo(m_path).canonicalFilePath()));
	m_player.play();
	fadeTo(m_volume, kFadeInMs);
}

void RecapMusic::fadeOut()
{
	if (m_player.playbackState() != QMediaPlayer::PlayingState) {
		stop();
		emit fadedOut();
		return;
	}
	fadeTo(0, kCloseFadeMs, [this] {
		stop();
		emit fadedOut();
	});
}

void RecapMusic::stop()
{
	m_fade.stop();
	m_afterFade = {};
	m_player.stop();
	m_player.setSource(QUrl());
	m_path.clear();
	if (!m_resumeHost)
		return;
	m_resumeHost = false;
	if (!m_host->playing()) {
		m_host->setVolume(0);
		m_host->resume();
	}
	fadeHost(m_hostVolume);
}
