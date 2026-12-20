// Plays one album's tracks in order with QMediaPlayer, moving on at the end of each track, as the Python app's
// play_album, play_index, next_track and previous_track do. Past the album's last track it emits albumEnded and
// leaves the choice to the window, which knows the grid's order (PlayerWindow.next_album): play the next album, or
// finish (PlayerWindow.finish_playback). The album is the map AlbumListModel::album gives.
#pragma once

#include <QAudioDevice>
#include <QAudioOutput>
#include <QMediaDevices>
#include <QMediaPlayer>
#include <QObject>
#include <QVariantMap>

class Playback : public QObject
{
	Q_OBJECT
	Q_PROPERTY(QVariantMap album READ album NOTIFY albumChanged)
	Q_PROPERTY(int trackIndex READ trackIndex NOTIFY trackChanged)
	Q_PROPERTY(QString trackTitle READ trackTitle NOTIFY trackChanged)
	Q_PROPERTY(bool playing READ playing NOTIFY playingChanged)
	Q_PROPERTY(qint64 positionMs READ positionMs NOTIFY positionChanged)
	Q_PROPERTY(qint64 durationMs READ durationMs NOTIFY durationChanged)
	Q_PROPERTY(qreal volume READ volume WRITE setVolume NOTIFY volumeChanged)
	// Whether the current track can be moved through (QMediaPlayer::isSeekable).
	Q_PROPERTY(bool seekable READ seekable NOTIFY seekableChanged)
	// The audio_output_device setting: the chosen output's id as hex, "" for the system's default.
	Q_PROPERTY(QString outputDevice READ outputDevice WRITE setOutputDevice NOTIFY outputDeviceChanged)

public:
	explicit Playback(QObject *parent = nullptr);

	QVariantMap album() const;
	int trackIndex() const;
	QString trackTitle() const;
	bool playing() const;
	qint64 positionMs() const;
	qint64 durationMs() const;
	bool seekable() const;
	qreal volume() const;
	void setVolume(qreal volume);
	QString outputDevice() const { return m_outputDevice; }
	void setOutputDevice(const QString &outputDevice);
	// The output the music plays on now: its id as hex (as the setting holds it) and its name.
	Q_INVOKABLE QVariantMap currentOutput() const;

	Q_INVOKABLE void playAlbum(const QVariantMap &album, int trackIndex);
	// restore_last_session's play_index(autoplay=False): the album's track made current without playing, at
	// positionMs once it has loaded (no further than its last millisecond, as finish_resume_seek).
	Q_INVOKABLE void cueAlbum(const QVariantMap &album, int trackIndex, qint64 positionMs);
	// save_session's position: where the current track is, or the place it is still waiting to move to.
	Q_INVOKABLE qint64 savedPositionMs() const;
	Q_INVOKABLE void togglePlay();
	Q_INVOKABLE void next();
	Q_INVOKABLE void previous();
	Q_INVOKABLE void seek(qint64 positionMs);
	// Stops and forgets the album, as when the last album has played out.
	Q_INVOKABLE void finish();
	// The recap's music (RecapMusic) pauses the album under it and plays it again after, on the same output.
	void pause();
	void resume();
	QAudioDevice audioDevice() const { return m_output.device(); }
	// prepare_metadata_save: when the current track is one of these files, lets go of it (paused, no source) so its
	// tags can be written, remembering where it was and whether it played.
	Q_INVOKABLE void releaseForSave(const QStringList &paths);
	// resume_metadata_playback: opens the released track again at its place, playing if it played.
	Q_INVOKABLE void resumeAfterSave();
	// refresh_metadata: the album read again after its tags changed; the same track stays current.
	Q_INVOKABLE void updateAlbum(const QVariantMap &album);

signals:
	void albumChanged();
	void trackChanged();
	void playingChanged();
	void positionChanged();
	void durationChanged();
	void volumeChanged();
	void seekableChanged();
	void outputDeviceChanged();
	// play_index: a track was made current to play (or cued paused); the listening stats count from here. Not sent
	// for Previous restarting the track, which only moves to its start, or for a tag save reopening it.
	void trackStarted();
	// finish_playback: nothing is current any more.
	void stopped();
	// Next went past the album's last track; playedOut is true when the track ended by itself rather than Next
	// being pressed.
	void albumEnded(bool playedOut);
	// playback_error: what to show on the status bar ("Playback error: " and this).
	void playbackError(const QString &message);

private:
	void play(int trackIndex);
	QVariantList tracks() const;
	// refresh_audio_output: the music moves to the chosen output (or the default, when it is gone or none is chosen),
	// keeping the track, its place, the volume and whether it plays.
	void updateOutput();

	QMediaPlayer m_player;
	QAudioOutput m_output;
	QMediaDevices m_devices;
	QString m_outputDevice;
	QVariantMap m_album;
	int m_trackIndex = -1;
	// The track let go of for a tag save: its path, place and whether it was playing.
	QString m_releasedPath;
	qint64 m_releasedPositionMs = 0;
	bool m_releasedPlaying = false;
	// A place to move to once the reopened track has loaded (-1: none); a position set before that may be lost.
	qint64 m_pendingPositionMs = -1;
};
