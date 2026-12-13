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
};
