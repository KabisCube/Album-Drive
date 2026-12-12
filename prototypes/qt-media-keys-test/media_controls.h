#pragma once

#include <QImage>
#include <QObject>
#include <QString>

#include <memory>

class QWindow;

// Windows' system media controls (SystemMediaTransportControls) for one window: media keys, the media overlay and
// the taskbar's media flyout send their buttons here, and the overlay shows the track that is set.
class MediaControls : public QObject {
	Q_OBJECT
public:
	explicit MediaControls(QWindow *window, QObject *parent = nullptr);
	~MediaControls() override;

	bool isReady() const;
	QString failure() const;
	void setPlaying(bool playing);
	void setTrack(const QString &title, const QString &artist, const QString &album, const QImage &cover);
	void setTimeline(qint64 positionMs, qint64 durationMs);

signals:
	void playRequested();
	void pauseRequested();
	void stopRequested();
	void nextRequested();
	void previousRequested();
	void seekRequested(qint64 positionMs);

private:
	struct State;
	std::unique_ptr<State> m_state;
	QString m_failure;
};
