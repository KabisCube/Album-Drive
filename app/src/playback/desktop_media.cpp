#include "desktop_media.h"

#include "library/album_list_model.h"

#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QStandardPaths>
#include <QStringList>
#include <QUrl>

#include <algorithm>
#include <cstdlib>

#ifdef Q_OS_ANDROID
#include <QJniEnvironment>
#include <QJniObject>
#include <QJsonDocument>
#include <QJsonObject>
#include <QPointer>
#endif

#ifdef ALBUM_DRIVE_MPRIS
#include <QDBusAbstractAdaptor>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusObjectPath>
#endif

namespace {
const QString kMprisPath = QStringLiteral("/org/mpris/MediaPlayer2");
const QString kServicePrefix = QStringLiteral("org.mpris.MediaPlayer2.");
const QString kServiceName = QStringLiteral("albumdrive");
const QString kDesktopEntry = QStringLiteral("album-drive");
const QString kIdentity = QStringLiteral("Album Drive");
const QString kPlayerInterface = QStringLiteral("org.mpris.MediaPlayer2.Player");
const QString kNoTrack = QStringLiteral("/org/mpris/MediaPlayer2/TrackList/NoTrack");
const QString kTrackPathPrefix = QStringLiteral("/org/albumdrive/track/t");
// A position this far from where steady playback would be counts as a jump, which listeners hear as Seeked.
constexpr qint64 kJumpMs = 1000;
constexpr qint64 kMicrosecondsPerMillisecond = 1000;
constexpr double kFullVolumePercent = 100;
// The hex digits of a track's or cover's hash used in its name.
constexpr int kHashBytes = 4;
const QString kCoverPrefix = QStringLiteral("now-playing-");

QString shortHash(const QString &text)
{
	return QString::fromLatin1(
		QCryptographicHash::hash(text.toUtf8(), QCryptographicHash::Sha1).left(kHashBytes).toHex());
}
#ifdef Q_OS_ANDROID
const char kBridgeClass[] = "org/albumdrive/MediaBridge";
// The one DesktopMedia the Java side's commands go to.
QPointer<DesktopMedia> androidMedia;

// MediaBridge.command (called on Android's main thread): handed to the app's thread.
void androidCommand(JNIEnv *, jclass, jstring name, jlong value)
{
	const QString command = QJniObject(name).toString();
	if (DesktopMedia *media = androidMedia.data())
		QMetaObject::invokeMethod(media, [media, command, value] { emit media->command(command, value); }, Qt::QueuedConnection);
}
#endif
}  // namespace

#ifdef ALBUM_DRIVE_MPRIS
class MprisRoot : public QDBusAbstractAdaptor
{
	Q_OBJECT
	Q_CLASSINFO("D-Bus Interface", "org.mpris.MediaPlayer2")
	Q_PROPERTY(bool CanQuit READ yes CONSTANT)
	Q_PROPERTY(bool CanRaise READ yes CONSTANT)
	Q_PROPERTY(bool HasTrackList READ no CONSTANT)
	Q_PROPERTY(QString Identity READ identity CONSTANT)
	Q_PROPERTY(QString DesktopEntry READ desktopEntry CONSTANT)
	Q_PROPERTY(QStringList SupportedUriSchemes READ none CONSTANT)
	Q_PROPERTY(QStringList SupportedMimeTypes READ none CONSTANT)

public:
	MprisRoot(QObject *holder, DesktopMedia *media) : QDBusAbstractAdaptor(holder), m_media(media) {}
	bool yes() const { return true; }
	bool no() const { return false; }
	QString identity() const { return kIdentity; }
	QString desktopEntry() const { return kDesktopEntry; }
	QStringList none() const { return {}; }

public slots:
	void Raise() { emit m_media->command(QStringLiteral("raise"), 0); }
	void Quit() { emit m_media->command(QStringLiteral("quit"), 0); }

private:
	DesktopMedia *m_media;
};

class MprisPlayer : public QDBusAbstractAdaptor
{
	Q_OBJECT
	Q_CLASSINFO("D-Bus Interface", "org.mpris.MediaPlayer2.Player")
	Q_PROPERTY(QString PlaybackStatus READ playbackStatus)
	Q_PROPERTY(QVariantMap Metadata READ metadata)
	Q_PROPERTY(double Volume READ volume WRITE setVolume)
	Q_PROPERTY(qlonglong Position READ position)
	Q_PROPERTY(double Rate READ rate)
	Q_PROPERTY(double MinimumRate READ rate CONSTANT)
	Q_PROPERTY(double MaximumRate READ rate CONSTANT)
	Q_PROPERTY(bool CanGoNext READ canGoNext)
	Q_PROPERTY(bool CanGoPrevious READ canGoPrevious)
	Q_PROPERTY(bool CanPlay READ canPlay)
	Q_PROPERTY(bool CanPause READ canPause)
	Q_PROPERTY(bool CanSeek READ canSeek)
	Q_PROPERTY(bool CanControl READ canControl CONSTANT)

public:
	MprisPlayer(QObject *holder, DesktopMedia *media) : QDBusAbstractAdaptor(holder), m_media(media)
	{
		connect(media, &DesktopMedia::seeked, this, &MprisPlayer::Seeked);
	}
	QString playbackStatus() const { return flag("PlaybackStatus").toString(); }
	QVariantMap metadata() const { return m_media->metadata(); }
	double volume() const { return m_media->volume(); }
	void setVolume(double volume) { m_media->setVolume(volume); }
	qlonglong position() const { return m_media->positionMs() * kMicrosecondsPerMillisecond; }
	double rate() const { return 1.0; }
	bool canGoNext() const { return flag("CanGoNext").toBool(); }
	bool canGoPrevious() const { return flag("CanGoPrevious").toBool(); }
	bool canPlay() const { return flag("CanPlay").toBool(); }
	bool canPause() const { return flag("CanPause").toBool(); }
	bool canSeek() const { return flag("CanSeek").toBool(); }
	bool canControl() const { return true; }

public slots:
	void Play() { emit m_media->command(QStringLiteral("play"), 0); }
	void Pause() { emit m_media->command(QStringLiteral("pause"), 0); }
	void PlayPause() { m_media->playPause(); }
	void Stop() { emit m_media->command(QStringLiteral("pause"), 0); }
	void Next() { emit m_media->command(QStringLiteral("next"), 0); }
	void Previous() { emit m_media->command(QStringLiteral("previous"), 0); }
	void Seek(qlonglong offset) { m_media->seekBy(offset); }
	void SetPosition(const QDBusObjectPath &track, qlonglong position) { m_media->setPosition(track.path(), position); }
	void OpenUri(const QString &) {}

signals:
	void Seeked(qlonglong Position);

private:
	QVariant flag(const char *name) const { return m_media->properties().value(QString::fromLatin1(name)); }
	DesktopMedia *m_media;
};

namespace {
// The track id travels as an object path; compared as its text, as QVariant can't compare that type itself.
QVariantMap comparable(QVariantMap properties)
{
	QVariantMap metadata = properties.value(QStringLiteral("Metadata")).toMap();
	const QString trackId = QStringLiteral("mpris:trackid");
	metadata[trackId] = metadata.value(trackId).value<QDBusObjectPath>().path();
	properties[QStringLiteral("Metadata")] = metadata;
	return properties;
}
}  // namespace
#endif

DesktopMedia::DesktopMedia(ArtworkStore *artworks, QObject *parent)
	: QObject(parent), m_artworks(artworks)
{
	m_properties = playerProperties();
}

DesktopMedia::~DesktopMedia()
{
	stop();
	if (!m_coverPath.isEmpty())
		QFile::remove(m_coverPath);
}

bool DesktopMedia::start()
{
#ifdef Q_OS_ANDROID
	if (m_androidStarted)
		return true;
	const JNINativeMethod methods[] = {
		{"command", "(Ljava/lang/String;J)V", reinterpret_cast<void *>(androidCommand)},
	};
	QJniEnvironment environment;
	if (!environment.registerNativeMethods(kBridgeClass, methods, std::size(methods)))
		return false;
	androidMedia = this;
	m_androidStarted = true;
	return true;
#endif
#ifdef ALBUM_DRIVE_MPRIS
	if (!m_service.isEmpty())
		return true;
	QDBusConnection bus = QDBusConnection::sessionBus();
	if (!bus.isConnected())
		return false;
	// The adaptors are children of a holder object, which the bus exports.
	auto *holder = new QObject(this);
	new MprisRoot(holder, this);
	new MprisPlayer(holder, this);
	if (!bus.registerObject(kMprisPath, holder, QDBusConnection::ExportAdaptors)) {
		delete holder;
		return false;
	}
	const QStringList services{kServicePrefix + kServiceName,
		kServicePrefix + kServiceName + QStringLiteral(".instance") + QString::number(QCoreApplication::applicationPid())};
	for (const QString &service : services) {
		if (bus.registerService(service)) {
			m_service = service;
			m_properties = playerProperties();
			connect(QCoreApplication::instance(), &QCoreApplication::aboutToQuit, this, &DesktopMedia::stop);
			return true;
		}
	}
	bus.unregisterObject(kMprisPath);
	delete holder;
#endif
	return false;
}

void DesktopMedia::stop()
{
#ifdef ALBUM_DRIVE_MPRIS
	if (m_service.isEmpty())
		return;
	QDBusConnection bus = QDBusConnection::sessionBus();
	bus.unregisterService(m_service);
	bus.unregisterObject(kMprisPath);
	m_service.clear();
#endif
}

void DesktopMedia::update(const QVariantMap &state)
{
	const bool wasPlaying = playing();
	m_state = state;
	coverUrl();
	if (playing() != wasPlaying)
		positionMoved(m_positionMs);
#ifdef Q_OS_ANDROID
	sendAndroidState();
#endif
#ifdef ALBUM_DRIVE_MPRIS
	if (m_service.isEmpty())
		return;
	const QVariantMap properties = playerProperties();
	const QVariantMap before = comparable(m_properties);
	const QVariantMap after = comparable(properties);
	QVariantMap changed;
	for (auto property = properties.constBegin(); property != properties.constEnd(); ++property)
		if (before.value(property.key()) != after.value(property.key()))
			changed.insert(property.key(), property.value());
	m_properties = properties;
	if (changed.isEmpty())
		return;
	QDBusMessage message = QDBusMessage::createSignal(kMprisPath, QStringLiteral("org.freedesktop.DBus.Properties"),
		QStringLiteral("PropertiesChanged"));
	message << kPlayerInterface << changed << QStringList();
	QDBusConnection::sessionBus().send(message);
#else
	m_properties = playerProperties();
#endif
}

void DesktopMedia::positionMoved(qint64 positionMs)
{
	m_positionMs = std::max<qint64>(0, positionMs);
	if (m_positionSeen && started()) {
		const qint64 expected = m_lastPositionMs + (m_lastPlaying ? m_sinceLastPosition.elapsed() : 0);
		if (std::llabs(m_positionMs - expected) > kJumpMs) {
			emit seeked(m_positionMs * kMicrosecondsPerMillisecond);
#ifdef Q_OS_ANDROID
			// sync_media after a seek: the session shows the new position.
			sendAndroidState();
#endif
		}
	}
	m_positionSeen = true;
	m_lastPositionMs = m_positionMs;
	m_lastPlaying = playing();
	m_sinceLastPosition.restart();
}

bool DesktopMedia::started() const
{
#ifdef Q_OS_ANDROID
	return m_androidStarted;
#else
	return !m_service.isEmpty();
#endif
}

void DesktopMedia::setSystemBars(const QColor &color)
{
#ifdef Q_OS_ANDROID
	const QString name = color.name(QColor::HexRgb);
	if (!m_androidStarted || name == m_systemBars)
		return;
	m_systemBars = name;
	QJniObject::callStaticMethod<void>(kBridgeClass, "setSystemBars", "(Ljava/lang/String;)V",
		QJniObject::fromString(name).object<jstring>());
#else
	Q_UNUSED(color);
#endif
}

#ifdef Q_OS_ANDROID
// AndroidMedia.update: state, title, artist, album, cover (a file), duration and position (ms), sent when any of them
// changed.
void DesktopMedia::sendAndroidState()
{
	if (!m_androidStarted)
		return;
	QJsonObject state{{QStringLiteral("state"), m_state.value(QStringLiteral("state")).toString()}};
	if (loaded()) {
		coverUrl();
		state.insert(QStringLiteral("title"), m_state.value(QStringLiteral("title")).toString());
		state.insert(QStringLiteral("artist"), m_state.value(QStringLiteral("artist")).toString());
		state.insert(QStringLiteral("album"), m_state.value(QStringLiteral("album")).toString());
		state.insert(QStringLiteral("cover"), m_coverPath);
		state.insert(QStringLiteral("duration"), durationMs());
		state.insert(QStringLiteral("position"), m_positionMs);
	}
	const QString text = QString::fromUtf8(QJsonDocument(state).toJson(QJsonDocument::Compact));
	if (text == m_androidState)
		return;
	m_androidState = text;
	QJniObject::callStaticMethod<void>(kBridgeClass, "receive", "(Ljava/lang/String;)V",
		QJniObject::fromString(text).object<jstring>());
}
#endif

bool DesktopMedia::playing() const
{
	return m_state.value(QStringLiteral("state")).toString() == QLatin1String("playing");
}

bool DesktopMedia::loaded() const
{
	return m_state.value(QStringLiteral("state"), QStringLiteral("stopped")).toString() != QLatin1String("stopped");
}

qint64 DesktopMedia::durationMs() const
{
	return std::max<qint64>(0, m_state.value(QStringLiteral("duration")).toLongLong());
}

QString DesktopMedia::trackPath() const
{
	if (!loaded())
		return kNoTrack;
	return kTrackPathPrefix + shortHash(m_state.value(QStringLiteral("track")).toString());
}

double DesktopMedia::volume() const
{
	return std::clamp(m_state.value(QStringLiteral("volume"), kFullVolumePercent).toDouble(), 0.0, kFullVolumePercent)
		/ kFullVolumePercent;
}

// android_media.cover_file: the playing album's cover written to the cache folder for the desktop to read, the
// previous one removed; none for an album without art.
QString DesktopMedia::coverUrl()
{
	const QString key = m_state.value(QStringLiteral("coverKey")).toString();
	if (key == m_coverKey)
		return m_coverPath.isEmpty() ? QString() : QUrl::fromLocalFile(m_coverPath).toString();
	if (!m_coverPath.isEmpty())
		QFile::remove(m_coverPath);
	m_coverKey = key;
	m_coverPath.clear();
	const QByteArray artwork = key.isEmpty() ? QByteArray() : m_artworks->artwork(key);
	if (artwork.isEmpty())
		return {};
	const QString folder = QStandardPaths::writableLocation(QStandardPaths::CacheLocation);
	QDir().mkpath(folder);
	const QString path = folder + QLatin1Char('/') + kCoverPrefix
		+ QString::fromLatin1(QCryptographicHash::hash(artwork, QCryptographicHash::Sha1).left(kHashBytes).toHex());
	QFile file(path);
	if (!file.open(QIODevice::WriteOnly) || file.write(artwork) != artwork.size())
		return {};
	m_coverPath = path;
	return QUrl::fromLocalFile(path).toString();
}

QVariantMap DesktopMedia::metadata() const
{
	QVariantMap data;
#ifdef ALBUM_DRIVE_MPRIS
	data.insert(QStringLiteral("mpris:trackid"), QVariant::fromValue(QDBusObjectPath(trackPath())));
#endif
	if (!loaded())
		return data;
	if (durationMs() > 0)
		data.insert(QStringLiteral("mpris:length"), qlonglong(durationMs() * kMicrosecondsPerMillisecond));
	const QString title = m_state.value(QStringLiteral("title")).toString();
	const QString album = m_state.value(QStringLiteral("album")).toString();
	const QString artist = m_state.value(QStringLiteral("artist")).toString();
	if (!title.isEmpty())
		data.insert(QStringLiteral("xesam:title"), title);
	if (!album.isEmpty())
		data.insert(QStringLiteral("xesam:album"), album);
	if (!artist.isEmpty())
		data.insert(QStringLiteral("xesam:artist"), QStringList{artist});
	if (!m_coverPath.isEmpty())
		data.insert(QStringLiteral("mpris:artUrl"), QUrl::fromLocalFile(m_coverPath).toString());
	return data;
}

QVariantMap DesktopMedia::playerProperties() const
{
	const bool isLoaded = loaded();
	const QString state = m_state.value(QStringLiteral("state")).toString();
	const QString status = state == QLatin1String("playing") ? QStringLiteral("Playing")
		: state == QLatin1String("paused") ? QStringLiteral("Paused") : QStringLiteral("Stopped");
	return {{QStringLiteral("PlaybackStatus"), status}, {QStringLiteral("Metadata"), metadata()},
		{QStringLiteral("Volume"), volume()},
		{QStringLiteral("CanGoNext"), isLoaded && m_state.value(QStringLiteral("canNext"), true).toBool()},
		{QStringLiteral("CanGoPrevious"), isLoaded}, {QStringLiteral("CanPlay"), isLoaded},
		{QStringLiteral("CanPause"), isLoaded}, {QStringLiteral("CanSeek"), isLoaded && durationMs() > 0}};
}

void DesktopMedia::playPause()
{
	emit command(playing() ? QStringLiteral("pause") : QStringLiteral("play"), 0);
}

void DesktopMedia::seekBy(qint64 offsetMicroseconds)
{
	const qint64 target = m_positionMs + offsetMicroseconds / kMicrosecondsPerMillisecond;
	if (durationMs() > 0 && target > durationMs())
		emit command(QStringLiteral("next"), 0);
	else
		emit command(QStringLiteral("seek"), std::max<qint64>(0, target));
}

void DesktopMedia::setPosition(const QString &track, qint64 positionMicroseconds)
{
	const qint64 position = positionMicroseconds / kMicrosecondsPerMillisecond;
	if (track == trackPath() && position >= 0 && position <= durationMs())
		emit command(QStringLiteral("seek"), position);
}

void DesktopMedia::setVolume(double volume)
{
	emit command(QStringLiteral("volume"), qRound64(std::clamp(volume, 0.0, 1.0) * kFullVolumePercent));
}

#include "desktop_media.moc"
