// year_recap.RecapMusic: the recap's album and song pages fade in the #1's music when its file is on this device.
// The album playing under it fades out and pauses, and fades back in once the recap's music has faded out at the end.
#pragma once

#include <QAudioOutput>
#include <QMediaPlayer>
#include <QObject>
#include <QVariantAnimation>

#include <functional>
#include <utility>

class Playback;

class RecapMusic : public QObject
{
	Q_OBJECT

public:
	explicit RecapMusic(Playback *host, QObject *parent = nullptr);
	// A recap opens: its music plays as loud as the album's music is now, on the same output.
	Q_INVOKABLE void begin();
	// A page's music: nothing for none, the one already playing or a missing file.
	Q_INVOKABLE void play(const QString &path);
	// The recap closes: its music fades out (at once when none plays), then fadedOut.
	Q_INVOKABLE void fadeOut();

signals:
	void fadedOut();

private:
	void fadeHost(double volume);
	void hostFaded();
	void fadeTo(double volume, int durationMs, std::function<void()> after = {});
	void start();
	void stop();

	Playback *m_host;
	double m_hostVolume = 0;
	bool m_resumeHost = false;
	QVariantAnimation m_hostFade;
	double m_volume = 0;
	QAudioOutput m_audio;
	QMediaPlayer m_player;
	QVariantAnimation m_fade;
	std::function<void()> m_afterFade;
	QString m_path;
};
