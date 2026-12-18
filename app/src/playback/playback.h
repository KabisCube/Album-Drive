// Plays one album's tracks in order with QMediaPlayer, moving on at the end of each track, as the Python app's
// play_album, play_index, next_track and previous_track do. Past the album's last track it emits albumEnded and
// leaves the choice to the window, which knows the grid's order (PlayerWindow.next_album): play the next album, or
// finish (PlayerWindow.finish_playback). The album is the map AlbumListModel::album gives.
#pragma once

#include <QAudioOutput>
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

	Q_INVOKABLE void playAlbum(const QVariantMap &album, int trackIndex);
	Q_INVOKABLE void togglePlay();
	Q_INVOKABLE void next();
	Q_INVOKABLE void previous();
	Q_INVOKABLE void seek(qint64 positionMs);
	// Stops and forgets the album, as when the last album has played out.
	Q_INVOKABLE void finish();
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
	// Next went past the album's last track; playedOut is true when the track ended by itself rather than Next
	// being pressed.
	void albumEnded(bool playedOut);

private:
	void play(int trackIndex);
	QVariantList tracks() const;

	QMediaPlayer m_player;
	QAudioOutput m_output;
	QVariantMap m_album;
	int m_trackIndex = -1;
	// The track let go of for a tag save: its path, place and whether it was playing.
	QString m_releasedPath;
	qint64 m_releasedPositionMs = 0;
	bool m_releasedPlaying = false;
	// A place to move to once the reopened track has loaded (-1: none); a position set before that may be lost.
	qint64 m_pendingPositionMs = -1;
};
