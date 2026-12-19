#include "listening_stats.h"

#include "playback/playback.h"
#include "settings/app_settings.h"
#include "tags/tag_fields.h"

#include <QDate>
#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QSqlDatabase>
#include <QSqlError>
#include <QSqlQuery>
#include <QStandardPaths>

#include <algorithm>

namespace {
const QString kTrackingKey = QStringLiteral("listening_stats_enabled");
const QString kRecapShownKey = QStringLiteral("recap_shown_year");
constexpr bool kTrackingDefault = true;
// PLAYED_SECONDS, STEP_TOLERANCE_MS, SAVE_EVERY_MS.
constexpr double kPlayedSeconds = 30;
constexpr qint64 kStepToleranceMs = 500;
constexpr qint64 kSaveEveryMs = 60000;
constexpr double kMsPerSecond = 1000;
const QString kFileName = QStringLiteral("listening.sqlite3");
const QString kDriver = QStringLiteral("QSQLITE");
// datetime.isoformat(timespec='seconds') of local time.
const QString kPlayedAtFormat = QStringLiteral("yyyy-MM-dd'T'HH:mm:ss");

QString databasePath()
{
	return QDir(QStandardPaths::writableLocation(QStandardPaths::AppDataLocation)).filePath(kFileName);
}

// read_genre: the first line of the genre tag, trimmed; nothing when the file cannot be read.
QString readGenre(const QString &path)
{
	const TagReport report = readTags(path);
	if (!report.opened)
		return {};
	const QString genre = report.fields.value(QStringLiteral("genre"));
	return genre.trimmed().isEmpty() ? QString() : genre.split(QLatin1Char('\n')).first().trimmed();
}

// A text column's value: Qt binds a null string as NULL, which the NOT NULL columns refuse; Python stores ''.
QString columnText(const QString &text)
{
	return text.isNull() ? QStringLiteral("") : text;
}

// "(? IS NULL OR year = ?)": all time when the year is not a number.
QVariant yearValue(const QVariant &year)
{
	bool isNumber = false;
	const int value = year.toInt(&isNumber);
	return isNumber && year.isValid() && !year.isNull() ? QVariant(value) : QVariant(QMetaType(QMetaType::Int));
}
}  // namespace

ListeningStats::ListeningStats(Playback *playback, AppSettings *settings, bool tracking, QObject *parent)
	: QObject(parent)
	, m_playback(playback)
	, m_settings(settings)
	, m_tracking(tracking)
	, m_connection(QStringLiteral("listening-stats"))
{
	if (!m_tracking)
		return;
	connect(m_playback, &Playback::trackStarted, this, &ListeningStats::start);
	connect(m_playback, &Playback::stopped, this, &ListeningStats::finish);
	connect(m_playback, &Playback::positionChanged, this, &ListeningStats::positionMoved);
}

ListeningStats::~ListeningStats()
{
	finish();
	if (QSqlDatabase::contains(m_connection)) {
		QSqlDatabase::database(m_connection, false).close();
		QSqlDatabase::removeDatabase(m_connection);
	}
}

bool ListeningStats::open(bool create)
{
	if (QSqlDatabase::contains(m_connection) && QSqlDatabase::database(m_connection, false).isOpen())
		return true;
	const QString path = databasePath();
	if (!create && !QFileInfo::exists(path))
		return false;
	if (!QDir().mkpath(QFileInfo(path).absolutePath())) {
		qWarning("Unable to make the listening stats folder for %s", qPrintable(path));
		return false;
	}
	QSqlDatabase database = QSqlDatabase::contains(m_connection) ? QSqlDatabase::database(m_connection, false)
		: QSqlDatabase::addDatabase(kDriver, m_connection);
	database.setDatabaseName(path);
	if (!database.open()) {
		qWarning("Unable to read listening stats: %s", qPrintable(database.lastError().text()));
		return false;
	}
	QSqlQuery query(database);
	if (!query.exec(QStringLiteral("CREATE TABLE IF NOT EXISTS plays (id INTEGER PRIMARY KEY, year INTEGER NOT NULL, "
			"played_at TEXT NOT NULL, title TEXT NOT NULL, artist TEXT NOT NULL, album TEXT NOT NULL, "
			"album_artist TEXT NOT NULL, genre TEXT NOT NULL, seconds REAL NOT NULL, "
			"folder TEXT NOT NULL, path TEXT NOT NULL)"))
		|| !query.exec(QStringLiteral("CREATE INDEX IF NOT EXISTS plays_by_year ON plays (year)"))) {
		qWarning("Unable to read listening stats: %s", qPrintable(query.lastError().text()));
		database.close();
		return false;
	}
	return true;
}

QVariantList ListeningStats::years()
{
	QVariantList found;
	if (!open(false))
		return found;
	QSqlQuery query(QSqlDatabase::database(m_connection));
	if (query.exec(QStringLiteral("SELECT DISTINCT year FROM plays ORDER BY year DESC")))
		while (query.next())
			found.append(query.value(0).toInt());
	return found;
}

bool ListeningStats::hasPlays(int year)
{
	if (!open(false))
		return false;
	QSqlQuery query(QSqlDatabase::database(m_connection));
	query.prepare(QStringLiteral("SELECT 1 FROM plays WHERE year = ? LIMIT 1"));
	query.addBindValue(year);
	return query.exec() && query.next();
}

void ListeningStats::clear()
{
	if (!open(false))
		return;
	QSqlQuery query(QSqlDatabase::database(m_connection));
	if (!query.exec(QStringLiteral("DELETE FROM plays")))
		qWarning("Unable to clear listening stats: %s", qPrintable(query.lastError().text()));
	changed();
}

// ListeningLog.top: the most played names (with their detail, as a song's artist), most plays first, then the most
// heard time; each with the folder and file it was played from most (latest first on a tie). The column names are
// this file's own, never the user's.
QVariantList ListeningStats::top(const QVariant &year, const QString &name, const QString &detail, int limit)
{
	const QString detailColumn = detail.isEmpty() ? QStringLiteral("''") : detail;
	const QSqlDatabase database = QSqlDatabase::database(m_connection);
	QSqlQuery ranked(database);
	ranked.prepare(QStringLiteral("SELECT %1, %2, COUNT(*) AS count FROM plays WHERE (? IS NULL OR year = ?) AND %1 != '' "
		"GROUP BY %1 COLLATE NOCASE, %2 COLLATE NOCASE ORDER BY count DESC, SUM(seconds) DESC LIMIT ?")
		.arg(name, detailColumn));
	ranked.addBindValue(year);
	ranked.addBindValue(year);
	ranked.addBindValue(limit);
	QVariantList entries;
	if (!ranked.exec())
		return entries;
	while (ranked.next()) {
		const QVariant nameValue = ranked.value(0);
		const QVariant detailValue = ranked.value(1);
		QSqlQuery place(database);
		place.prepare(QStringLiteral("SELECT folder, path FROM plays WHERE (? IS NULL OR year = ?) "
			"AND %1 = ? COLLATE NOCASE AND %2 = ? COLLATE NOCASE "
			"GROUP BY path ORDER BY COUNT(*) DESC, MAX(played_at) DESC LIMIT 1").arg(name, detailColumn));
		place.addBindValue(year);
		place.addBindValue(year);
		place.addBindValue(nameValue);
		place.addBindValue(detailValue);
		const bool placed = place.exec() && place.next();
		entries.append(QVariantMap{{QStringLiteral("name"), nameValue.toString()},
			{QStringLiteral("detail"), detailValue.toString()}, {QStringLiteral("count"), ranked.value(2).toInt()},
			{QStringLiteral("folder"), placed ? place.value(0).toString() : QString()},
			{QStringLiteral("path"), placed ? place.value(1).toString() : QString()}});
	}
	return entries;
}

QVariantMap ListeningStats::summary(const QVariant &year, int limit)
{
	const QVariant shownYear = yearValue(year);
	QVariantMap result{{QStringLiteral("year"), shownYear}, {QStringLiteral("plays"), 0},
		{QStringLiteral("seconds"), 0.0}, {QStringLiteral("differentSongs"), 0},
		{QStringLiteral("songs"), QVariantList()}, {QStringLiteral("albums"), QVariantList()},
		{QStringLiteral("genres"), QVariantList()}};
	if (!open(false))
		return result;
	const QSqlDatabase database = QSqlDatabase::database(m_connection);
	QSqlQuery totals(database);
	totals.prepare(QStringLiteral("SELECT COUNT(*), COALESCE(SUM(seconds), 0) FROM plays WHERE (? IS NULL OR year = ?)"));
	totals.addBindValue(shownYear);
	totals.addBindValue(shownYear);
	if (totals.exec() && totals.next()) {
		result[QStringLiteral("plays")] = totals.value(0).toInt();
		result[QStringLiteral("seconds")] = totals.value(1).toDouble();
	}
	QSqlQuery different(database);
	different.prepare(QStringLiteral("SELECT COUNT(*) FROM (SELECT 1 FROM plays WHERE (? IS NULL OR year = ?) "
		"GROUP BY title COLLATE NOCASE, artist COLLATE NOCASE)"));
	different.addBindValue(shownYear);
	different.addBindValue(shownYear);
	if (different.exec() && different.next())
		result[QStringLiteral("differentSongs")] = different.value(0).toInt();
	result[QStringLiteral("songs")] = top(shownYear, QStringLiteral("title"), QStringLiteral("artist"), limit);
	result[QStringLiteral("albums")] = top(shownYear, QStringLiteral("album"), QStringLiteral("album_artist"), limit);
	result[QStringLiteral("genres")] = top(shownYear, QStringLiteral("genre"), QString(), limit);
	return result;
}

QVariant ListeningStats::pendingRecap()
{
	const int year = QDate::currentDate().year() - 1;
	// A null QVariant would reach QML as undefined; this one is null.
	if (!trackingEnabled() || m_settings->value(kRecapShownKey, 0).toInt() >= year || !hasPlays(year))
		return QVariant::fromValue(nullptr);
	return summary(year);
}

bool ListeningStats::trackingEnabled() const
{
	return m_settings->value(kTrackingKey, kTrackingDefault).toBool();
}

void ListeningStats::start()
{
	finish();
	const QVariantMap album = m_playback->album();
	const QVariantList tracks = album.value(QStringLiteral("tracks")).toList();
	const int index = m_playback->trackIndex();
	if (index < 0 || index >= tracks.size())
		return;
	m_album = album;
	m_track = tracks.at(index).toMap();
}

void ListeningStats::positionMoved()
{
	if (m_track.isEmpty())
		return;
	const qint64 previous = m_lastPosition;
	const qint64 position = m_playback->positionMs();
	m_lastPosition = position;
	const bool timed = m_clock.isValid();
	const qint64 elapsed = timed ? m_clock.restart() : 0;
	if (!timed)
		m_clock.start();
	if (previous < 0 || !timed || !m_playback->playing())
		return;
	const qint64 step = position - previous;
	if (step <= 0 || step > elapsed + kStepToleranceMs)
		return;
	m_heardMs += step;
	if (m_play < 0 && m_heardMs >= neededMs())
		record();
	else if (m_play > 0 && m_heardMs - m_savedMs >= kSaveEveryMs)
		saveHeardTime();
}

qint64 ListeningStats::neededMs() const
{
	const double seconds = m_track.value(QStringLiteral("seconds")).toDouble();
	const double length = seconds > 0 ? seconds : m_playback->durationMs() / kMsPerSecond;
	return qint64(std::min(kPlayedSeconds, length > 0 ? length / 2 : kPlayedSeconds) * kMsPerSecond);
}

void ListeningStats::record()
{
	m_play = 0;
	if (!trackingEnabled() || !open(true))
		return;
	const QString trackArtist = m_track.value(QStringLiteral("artist")).toString();
	const QString albumArtist = m_album.value(QStringLiteral("artist")).toString();
	const QString path = m_track.value(QStringLiteral("path")).toString();
	const QDateTime now = QDateTime::currentDateTime();
	QSqlQuery query(QSqlDatabase::database(m_connection));
	query.prepare(QStringLiteral("INSERT INTO plays (year, played_at, title, artist, album, album_artist, genre, seconds, "
		"folder, path) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)"));
	query.addBindValue(now.date().year());
	query.addBindValue(now.toString(kPlayedAtFormat));
	query.addBindValue(columnText(m_track.value(QStringLiteral("title")).toString()));
	query.addBindValue(columnText(trackArtist.isEmpty() ? albumArtist : trackArtist));
	query.addBindValue(columnText(m_album.value(QStringLiteral("title")).toString()));
	query.addBindValue(columnText(albumArtist.isEmpty() ? trackArtist : albumArtist));
	query.addBindValue(columnText(readGenre(path)));
	query.addBindValue(m_heardMs / kMsPerSecond);
	query.addBindValue(columnText(m_album.value(QStringLiteral("key")).toString()));
	query.addBindValue(columnText(path));
	if (!query.exec()) {
		qWarning("Unable to save a play: %s", qPrintable(query.lastError().text()));
		return;
	}
	m_play = query.lastInsertId().toLongLong();
	m_savedMs = m_heardMs;
	changed();
}

void ListeningStats::saveHeardTime()
{
	if (!open(true))
		return;
	QSqlQuery query(QSqlDatabase::database(m_connection));
	query.prepare(QStringLiteral("UPDATE plays SET seconds = ? WHERE id = ?"));
	query.addBindValue(m_heardMs / kMsPerSecond);
	query.addBindValue(m_play);
	if (!query.exec()) {
		qWarning("Unable to save listening time: %s", qPrintable(query.lastError().text()));
		return;
	}
	m_savedMs = m_heardMs;
	changed();
}

void ListeningStats::finish()
{
	if (m_play > 0 && m_heardMs != m_savedMs)
		saveHeardTime();
	m_track.clear();
	m_album.clear();
	m_play = -1;
	m_heardMs = 0;
	m_savedMs = 0;
	m_lastPosition = -1;
	m_clock.invalidate();
}

void ListeningStats::changed()
{
	++m_revision;
	emit revisionChanged();
}
