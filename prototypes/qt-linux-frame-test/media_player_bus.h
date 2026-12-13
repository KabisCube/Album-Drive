#pragma once
// A minimal MPRIS media player on the session bus, so the desktop's media keys and media widget can reach the test.
// It plays nothing: it only reports every command it receives (commandReceived) and keeps a playing/paused state.

#include <QObject>
#include <QString>

class MediaPlayerBus : public QObject
{
	Q_OBJECT
	Q_PROPERTY(bool registered READ registered CONSTANT)
	Q_PROPERTY(bool playing READ playing NOTIFY playingChanged)

public:
	explicit MediaPlayerBus(QObject *parent = nullptr);
	bool registered() const { return m_registered; }
	bool playing() const { return m_playing; }
	QString playbackStatus() const;
	void setPlaying(bool playing);
	void receive(const QString &command);

signals:
	void commandReceived(const QString &command);
	void playingChanged();

private:
	bool m_registered = false;
	bool m_playing = false;
};
