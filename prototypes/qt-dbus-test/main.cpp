// Minimal MPRIS player: proves a C++ Qt 6 app can join the Linux session bus, claim a media player
// name, publish the two MPRIS interfaces, answer method calls and announce property changes.
// It only reports what happened; run_test.sh checks it from outside with busctl.

#include <QCoreApplication>
#include <QDBusAbstractAdaptor>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QStringList>
#include <QTextStream>
#include <QVariantMap>
#include <cstdio>

static const QString kObjectPath = QStringLiteral("/org/mpris/MediaPlayer2");
static const QString kServiceName = QStringLiteral("org.mpris.MediaPlayer2.albumdrive_qt_dbus_test");
static const QString kPlayerInterface = QStringLiteral("org.mpris.MediaPlayer2.Player");
static const QString kPropertiesInterface = QStringLiteral("org.freedesktop.DBus.Properties");
static const QString kTrackIdPath = QStringLiteral("/org/albumdrive/test/track1");
// MPRIS lengths and positions are in microseconds.
static const qlonglong kTrackLengthMicroseconds = 180LL * 1000 * 1000;

static void report(const QString &line)
{
	QTextStream(stdout) << line << Qt::endl;
}

class Player : public QObject
{
	Q_OBJECT

public:
	QString playbackStatus = QStringLiteral("Paused");

	void setPlaybackStatus(const QString &status)
	{
		playbackStatus = status;
		QDBusMessage changed = QDBusMessage::createSignal(kObjectPath, kPropertiesInterface,
			QStringLiteral("PropertiesChanged"));
		changed << kPlayerInterface << QVariantMap{{QStringLiteral("PlaybackStatus"), status}} << QStringList();
		const bool sent = QDBusConnection::sessionBus().send(changed);
		report(QStringLiteral("PropertiesChanged sent=%1 status=%2").arg(sent ? "yes" : "no", status));
	}
};

class RootAdaptor : public QDBusAbstractAdaptor
{
	Q_OBJECT
	Q_CLASSINFO("D-Bus Interface", "org.mpris.MediaPlayer2")
	Q_PROPERTY(QString Identity READ identity)
	Q_PROPERTY(QString DesktopEntry READ desktopEntry)
	Q_PROPERTY(bool CanQuit READ canQuit)
	Q_PROPERTY(bool CanRaise READ canRaise)
	Q_PROPERTY(bool HasTrackList READ hasTrackList)
	Q_PROPERTY(QStringList SupportedUriSchemes READ supportedUriSchemes)
	Q_PROPERTY(QStringList SupportedMimeTypes READ supportedMimeTypes)

public:
	explicit RootAdaptor(Player *player) : QDBusAbstractAdaptor(player) {}
	QString identity() const { return QStringLiteral("Album Drive D-Bus test"); }
	QString desktopEntry() const { return QStringLiteral("album-drive"); }
	bool canQuit() const { return true; }
	bool canRaise() const { return false; }
	bool hasTrackList() const { return false; }
	QStringList supportedUriSchemes() const { return {QStringLiteral("file")}; }
	QStringList supportedMimeTypes() const { return {}; }

public slots:
	void Raise() {}
	void Quit()
	{
		report(QStringLiteral("Quit received"));
		QCoreApplication::quit();
	}
};

class PlayerAdaptor : public QDBusAbstractAdaptor
{
	Q_OBJECT
	Q_CLASSINFO("D-Bus Interface", "org.mpris.MediaPlayer2.Player")
	Q_PROPERTY(QString PlaybackStatus READ playbackStatus)
	Q_PROPERTY(QVariantMap Metadata READ metadata)
	Q_PROPERTY(double Volume READ volume)
	Q_PROPERTY(qlonglong Position READ position)
	Q_PROPERTY(double Rate READ rate)
	Q_PROPERTY(double MinimumRate READ rate)
	Q_PROPERTY(double MaximumRate READ rate)
	Q_PROPERTY(bool CanGoNext READ yes)
	Q_PROPERTY(bool CanGoPrevious READ yes)
	Q_PROPERTY(bool CanPlay READ yes)
	Q_PROPERTY(bool CanPause READ yes)
	Q_PROPERTY(bool CanSeek READ no)
	Q_PROPERTY(bool CanControl READ yes)

public:
	explicit PlayerAdaptor(Player *player) : QDBusAbstractAdaptor(player), player(player) {}
	QString playbackStatus() const { return player->playbackStatus; }
	QVariantMap metadata() const
	{
		return {
			{QStringLiteral("mpris:trackid"), QVariant::fromValue(QDBusObjectPath(kTrackIdPath))},
			{QStringLiteral("mpris:length"), kTrackLengthMicroseconds},
			{QStringLiteral("xesam:title"), QStringLiteral("Test track")},
			{QStringLiteral("xesam:album"), QStringLiteral("Test album")},
			{QStringLiteral("xesam:artist"), QStringList{QStringLiteral("Test artist")}},
		};
	}
	double volume() const { return 1.0; }
	qlonglong position() const { return 0; }
	double rate() const { return 1.0; }
	bool yes() const { return true; }
	bool no() const { return false; }

public slots:
	void Play() { report(QStringLiteral("Play received")); player->setPlaybackStatus(QStringLiteral("Playing")); }
	void Pause() { report(QStringLiteral("Pause received")); player->setPlaybackStatus(QStringLiteral("Paused")); }
	void PlayPause()
	{
		report(QStringLiteral("PlayPause received"));
		const bool playing = player->playbackStatus == QStringLiteral("Playing");
		player->setPlaybackStatus(playing ? QStringLiteral("Paused") : QStringLiteral("Playing"));
	}
	void Stop() { report(QStringLiteral("Stop received")); player->setPlaybackStatus(QStringLiteral("Stopped")); }
	void Next() { report(QStringLiteral("Next received")); }
	void Previous() { report(QStringLiteral("Previous received")); }

private:
	Player *player;
};

int main(int argc, char *argv[])
{
	QCoreApplication app(argc, argv);
	report(QStringLiteral("Qt runtime version %1").arg(QString::fromLatin1(qVersion())));

	QDBusConnection bus = QDBusConnection::sessionBus();
	if (!bus.isConnected()) {
		report(QStringLiteral("FAIL session bus not connected: %1").arg(bus.lastError().message()));
		return 1;
	}
	report(QStringLiteral("Session bus connected"));

	Player player;
	new RootAdaptor(&player);
	new PlayerAdaptor(&player);
	if (!bus.registerObject(kObjectPath, &player, QDBusConnection::ExportAdaptors)) {
		report(QStringLiteral("FAIL registerObject: %1").arg(bus.lastError().message()));
		return 1;
	}
	if (!bus.registerService(kServiceName)) {
		report(QStringLiteral("FAIL registerService: %1").arg(bus.lastError().message()));
		return 1;
	}
	report(QStringLiteral("Registered %1").arg(kServiceName));
	return app.exec();
}

#include "main.moc"
