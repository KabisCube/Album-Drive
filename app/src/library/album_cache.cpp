#include "album_cache.h"

#include <QDir>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSqlDatabase>
#include <QSqlError>
#include <QSqlQuery>
#include <QStandardPaths>
#include <QVariant>
#include <atomic>

namespace {

// Not Python's library.sqlite3: that file sits in the same folder with another table and stamps, and both apps would
// overwrite each other's rows.
const QString kFileName = QStringLiteral("album-cache.sqlite3");
const QString kDriver = QStringLiteral("QSQLITE");
// sqlite3.connect(timeout=.5): how long a write waits for another connection's lock.
constexpr int kBusyTimeoutMs = 500;

// str(folder.resolve()): the folder with symbolic links followed, as given when it can't be resolved.
QString folderKey(const QString &folder)
{
	const QString resolved = QFileInfo(folder).canonicalFilePath();
	return resolved.isEmpty() ? QDir::cleanPath(folder) : resolved;
}

QString uniqueConnectionName()
{
	static std::atomic_int made {0};
	return QStringLiteral("album-cache-%1").arg(made++);
}

}  // namespace

QString libraryCachePath()
{
	return QDir(QStandardPaths::writableLocation(QStandardPaths::CacheLocation)).filePath(kFileName);
}

AlbumCache::AlbumCache(const QString &path)
	: m_connection(uniqueConnectionName())
{
	if (path.isEmpty() || !QDir().mkpath(QFileInfo(path).absolutePath())) {
		qWarning("Album cache unavailable: unable to make the folder for %s", qPrintable(path));
		return;
	}
	QSqlDatabase database = QSqlDatabase::addDatabase(kDriver, m_connection);
	database.setDatabaseName(path);
	database.setConnectOptions(QStringLiteral("QSQLITE_BUSY_TIMEOUT=%1").arg(kBusyTimeoutMs));
	if (!database.open()) {
		qWarning("Album cache unavailable: %s", qPrintable(database.lastError().text()));
		return;
	}
	QSqlQuery query(database);
	if (!query.exec(QStringLiteral("PRAGMA journal_mode=WAL"))
		|| !query.exec(QStringLiteral("CREATE TABLE IF NOT EXISTS albums "
			"(folder TEXT PRIMARY KEY, stamp TEXT, metadata TEXT, artwork BLOB)"))) {
		qWarning("Album cache unavailable: %s", qPrintable(query.lastError().text()));
		database.close();
		return;
	}
	m_open = true;
}

AlbumCache::~AlbumCache()
{
	if (QSqlDatabase::contains(m_connection)) {
		{
			QSqlDatabase database = QSqlDatabase::database(m_connection, false);
			if (m_inTransaction)
				database.commit();
			database.close();
		}
		QSqlDatabase::removeDatabase(m_connection);
	}
}

bool AlbumCache::load(const QString &folder, const QString &stamp, Album &album)
{
	if (!m_open || stamp.isEmpty())
		return false;
	QSqlQuery query(QSqlDatabase::database(m_connection, false));
	query.prepare(QStringLiteral("SELECT metadata, artwork FROM albums WHERE folder = ? AND stamp = ?"));
	query.addBindValue(folderKey(folder));
	query.addBindValue(stamp);
	if (!query.exec() || !query.next())
		return false;
	QJsonParseError problem;
	const QJsonDocument metadata = QJsonDocument::fromJson(query.value(0).toByteArray(), &problem);
	if (problem.error != QJsonParseError::NoError || !metadata.isObject())
		return false;
	const QJsonObject fields = metadata.object();
	Album read;
	read.folder = folder;
	read.title = fields.value(QStringLiteral("title")).toString();
	read.artist = fields.value(QStringLiteral("artist")).toString();
	read.hasAlbumTitle = fields.value(QStringLiteral("has_album_title")).toBool();
	read.releaseDate = fields.value(QStringLiteral("release_date")).toString();
	read.artwork = query.value(1).toByteArray();
	for (const QJsonValue &value : fields.value(QStringLiteral("tracks")).toArray()) {
		const QJsonObject entry = value.toObject();
		Track track;
		track.path = entry.value(QStringLiteral("path")).toString();
		track.title = entry.value(QStringLiteral("title")).toString();
		track.artist = entry.value(QStringLiteral("artist")).toString();
		track.album = entry.value(QStringLiteral("album")).toString();
		track.disc = entry.value(QStringLiteral("disc")).toInt();
		track.number = entry.value(QStringLiteral("number")).toInt();
		track.seconds = entry.value(QStringLiteral("seconds")).toDouble();
		track.releaseDate = entry.value(QStringLiteral("release_date")).toString();
		read.tracks.append(track);
	}
	album = read;
	return true;
}

void AlbumCache::store(const Album &album, const QString &stamp)
{
	if (!m_open || stamp.isEmpty())
		return;
	QSqlDatabase database = QSqlDatabase::database(m_connection, false);
	if (!m_inTransaction)
		m_inTransaction = database.transaction();
	QJsonArray tracks;
	for (const Track &track : album.tracks) {
		tracks.append(QJsonObject {
			{QStringLiteral("path"), track.path},
			{QStringLiteral("title"), track.title},
			{QStringLiteral("artist"), track.artist},
			{QStringLiteral("album"), track.album},
			{QStringLiteral("disc"), track.disc},
			{QStringLiteral("number"), track.number},
			{QStringLiteral("seconds"), track.seconds},
			{QStringLiteral("release_date"), track.releaseDate},
		});
	}
	const QJsonObject metadata {
		{QStringLiteral("title"), album.title},
		{QStringLiteral("artist"), album.artist},
		{QStringLiteral("has_album_title"), album.hasAlbumTitle},
		{QStringLiteral("release_date"), album.releaseDate},
		{QStringLiteral("tracks"), tracks},
	};
	QSqlQuery query(database);
	query.prepare(QStringLiteral("INSERT OR REPLACE INTO albums VALUES (?, ?, ?, ?)"));
	query.addBindValue(folderKey(album.folder));
	query.addBindValue(stamp);
	query.addBindValue(QJsonDocument(metadata).toJson(QJsonDocument::Compact));
	// A null QByteArray binds as NULL, which reads back as an empty one: no cover either way.
	query.addBindValue(album.artwork);
	query.exec();  // like Python, a failed write only means the album is read again next time
}
