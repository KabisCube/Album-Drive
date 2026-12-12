#pragma once

#include <QAudioOutput>
#include <QMediaPlayer>
#include <QObject>
#include <QStringList>

class MediaControls;

// A minimal queue player whose state the system media controls mirror, and which obeys their buttons.
class Player : public QObject {
	Q_OBJECT
	Q_PROPERTY(QString title READ title NOTIFY trackChanged)
	Q_PROPERTY(QString artist READ artist NOTIFY trackChanged)
	Q_PROPERTY(int trackIndex READ trackIndex NOTIFY trackChanged)
	Q_PROPERTY(int trackCount READ trackCount CONSTANT)
	Q_PROPERTY(bool playing READ isPlaying NOTIFY playingChanged)
	Q_PROPERTY(qint64 position READ position NOTIFY positionChanged)
	Q_PROPERTY(QStringList events READ events NOTIFY eventsChanged)
public:
	Player(const QStringList &files, MediaControls *controls, bool muted, QObject *parent = nullptr);

	QString title() const;
	QString artist() const;
	QString album() const;
	int trackIndex() const;
	int trackCount() const;
	bool isPlaying() const;
	qint64 position() const;
	QStringList events() const;

	Q_INVOKABLE void play();
	Q_INVOKABLE void pause();
	Q_INVOKABLE void next();
	Q_INVOKABLE void previous();
	void seek(qint64 positionMs);

protected:
	bool eventFilter(QObject *watched, QEvent *event) override;

signals:
	void trackChanged();
	void playingChanged();
	void positionChanged();
	void eventsChanged();

private:
	void load(int index);
	void noteEvent(const QString &source, const QString &action);
	void updateTrackDetails();

	QStringList m_files;
	MediaControls *m_controls;
	QMediaPlayer m_player;
	QAudioOutput m_output;
	int m_index = 0;
	qint64 m_lastTimelinePosition = 0;
	QString m_title;
	QString m_artist;
	QString m_album;
	QStringList m_events;
};
