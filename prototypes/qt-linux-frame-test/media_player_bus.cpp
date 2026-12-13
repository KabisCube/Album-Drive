#include "media_player_bus.h"

#include <QDBusAbstractAdaptor>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QStringList>
#include <QVariantMap>

namespace {
const QString kObjectPath = QStringLiteral("/org/mpris/MediaPlayer2");
const QString kServiceName = QStringLiteral("org.mpris.MediaPlayer2.albumdrive_linux_frame_test");
const QString kPlayerInterface = QStringLiteral("org.mpris.MediaPlayer2.Player");
const QString kPropertiesInterface = QStringLiteral("org.freedesktop.DBus.Properties");
const QString kTrackIdPath = QStringLiteral("/org/albumdrive/test/track1");
// MPRIS lengths are in microseconds; the track is not real, only shown in the desktop's media widget.
constexpr qlonglong kMicrosecondsPerSecond = 1000LL * 1000;
constexpr qlonglong kTrackLengthSeconds = 180;

class RootAdaptor : public QDBusAbstractAdaptor
{
	Q_OBJECT
	Q_CLASSINFO("D-Bus Interface", "org.mpris.MediaPlayer2")
	Q_PROPERTY(QString Identity READ identity)
	Q_PROPERTY(QString DesktopEntry READ desktopEntry)
	Q_PROPERTY(bool CanQuit READ no)
	Q_PROPERTY(bool CanRaise READ no)
	Q_PROPERTY(bool HasTrackList READ no)
	Q_PROPERTY(QStringList SupportedUriSchemes READ none)
	Q_PROPERTY(QStringList SupportedMimeTypes READ none)

public:
	explicit RootAdaptor(MediaPlayerBus *player) : QDBusAbstractAdaptor(player) {}
	QString identity() const { return QStringLiteral("Album Drive frame test"); }
	QString desktopEntry() const { return QStringLiteral("album-drive"); }
	bool no() const { return false; }
	QStringList none() const { return {}; }

public slots:
	void Raise() {}
	void Quit() {}
};

class PlayerAdaptor : public QDBusAbstractAdaptor
{
	Q_OBJECT
	Q_CLASSINFO("D-Bus Interface", "org.mpris.MediaPlayer2.Player")
	Q_PROPERTY(QString PlaybackStatus READ playbackStatus)
	Q_PROPERTY(QVariantMap Metadata READ metadata)
	Q_PROPERTY(double Volume READ one)
	Q_PROPERTY(qlonglong Position READ position)
	Q_PROPERTY(double Rate READ one)
	Q_PROPERTY(double MinimumRate READ one)
	Q_PROPERTY(double MaximumRate READ one)
	Q_PROPERTY(bool CanGoNext READ yes)
	Q_PROPERTY(bool CanGoPrevious READ yes)
	Q_PROPERTY(bool CanPlay READ yes)
	Q_PROPERTY(bool CanPause READ yes)
	Q_PROPERTY(bool CanSeek READ no)
	Q_PROPERTY(bool CanControl READ yes)

public:
	explicit PlayerAdaptor(MediaPlayerBus *player) : QDBusAbstractAdaptor(player), m_player(player) {}
	QString playbackStatus() const { return m_player->playbackStatus(); }
	QVariantMap metadata() const
	{
		return {{QStringLiteral("mpris:trackid"), QVariant::fromValue(QDBusObjectPath(kTrackIdPath))},
			{QStringLiteral("mpris:length"), kTrackLengthSeconds * kMicrosecondsPerSecond},
			{QStringLiteral("xesam:title"), QStringLiteral("Frame test track")},
			{QStringLiteral("xesam:artist"), QStringList{QStringLiteral("Album Drive")}},
			{QStringLiteral("xesam:album"), QStringLiteral("Linux checks")}};
	}
	double one() const { return 1.0; }
	qlonglong position() const { return 0; }
	bool yes() const { return true; }
	bool no() const { return false; }

public slots:
	void Play() { m_player->receive(QStringLiteral("Play")); m_player->setPlaying(true); }
	void Pause() { m_player->receive(QStringLiteral("Pause")); m_player->setPlaying(false); }
	void PlayPause() { m_player->receive(QStringLiteral("PlayPause")); m_player->setPlaying(!m_player->playing()); }
	void Stop() { m_player->receive(QStringLiteral("Stop")); m_player->setPlaying(false); }
	void Next() { m_player->receive(QStringLiteral("Next")); }
	void Previous() { m_player->receive(QStringLiteral("Previous")); }
	void Seek(qlonglong) { m_player->receive(QStringLiteral("Seek")); }
	void SetPosition(const QDBusObjectPath &, qlonglong) { m_player->receive(QStringLiteral("SetPosition")); }
	void OpenUri(const QString &) { m_player->receive(QStringLiteral("OpenUri")); }

private:
	MediaPlayerBus *m_player;
};
} // namespace

MediaPlayerBus::MediaPlayerBus(QObject *parent) : QObject(parent)
{
	new RootAdaptor(this);
	new PlayerAdaptor(this);
	QDBusConnection bus = QDBusConnection::sessionBus();
	m_registered = bus.isConnected() && bus.registerService(kServiceName)
		&& bus.registerObject(kObjectPath, this, QDBusConnection::ExportAdaptors);
}

QString MediaPlayerBus::playbackStatus() const
{
	return m_playing ? QStringLiteral("Playing") : QStringLiteral("Paused");
}

void MediaPlayerBus::setPlaying(bool playing)
{
	if (playing == m_playing)
		return;
	m_playing = playing;
	QDBusMessage changed = QDBusMessage::createSignal(kObjectPath, kPropertiesInterface, QStringLiteral("PropertiesChanged"));
	changed << kPlayerInterface << QVariantMap{{QStringLiteral("PlaybackStatus"), playbackStatus()}} << QStringList();
	QDBusConnection::sessionBus().send(changed);
	emit playingChanged();
}

void MediaPlayerBus::receive(const QString &command)
{
	emit commandReceived(command);
}

#include "media_player_bus.moc"
