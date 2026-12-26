#include "album_list_model.h"

#include "case/sleeve_store.h"
#include "library/album_cache.h"
#include "case/tray_color.h"
#include "library/folder_search.h"

#include <QCryptographicHash>
#include <QDir>
#include <QElapsedTimer>
#include <QSettings>
#include <QUrl>
#include <QtConcurrent/QtConcurrentRun>

#include <algorithm>

namespace {
const QString kCustomSortMode = QStringLiteral("custom");
// Scanner.run's progress: a count is passed on only this long after the last one (Python's .1 s), the first at once.
constexpr qint64 kScanProgressMs = 100;
// PlayerWindow.custom_order_key: each folder's custom order is kept under this group, by the SHA-256 of the folder's
// path (forward slashes, case folded).
const QString kCustomOrderGroup = QStringLiteral("album_custom_order");

// Each refreshed album's cover revision (see artworkUrl); albums never refreshed are at revision 0. Used on the
// GUI thread only.
QHash<QString, int> &artworkRevisions()
{
	static QHash<QString, int> revisions;
	return revisions;
}
}

void ArtworkStore::replace(const QHash<QString, QByteArray> &artworks)
{
	QMutexLocker lock(&m_mutex);
	m_artworks = artworks;
}

void ArtworkStore::insert(const QString &key, const QByteArray &artwork)
{
	QMutexLocker lock(&m_mutex);
	m_artworks.insert(key, artwork);
}

QByteArray ArtworkStore::artwork(const QString &key) const
{
	QMutexLocker lock(&m_mutex);
	return m_artworks.value(key);
}

AlbumListModel::AlbumListModel(ArtworkStore *artworks, SleeveStore *sleeves, QObject *parent)
	: QAbstractListModel(parent), m_artworks(artworks), m_sleeves(sleeves)
{
	// A new ink or size gives every sleeve a new address (the covers' stay as they were).
	connect(m_sleeves, &SleeveStore::restyled, this, [this] {
		if (!m_shown.isEmpty())
			emit dataChanged(index(0), index(int(m_shown.size()) - 1), {ArtworkUrlRole});
	});
	connect(&m_watcher, &QFutureWatcher<QVector<ScannedAlbum>>::finished, this, &AlbumListModel::finished);
	connect(&m_refreshWatcher, &QFutureWatcher<QVector<ScannedAlbum>>::finished, this, &AlbumListModel::refreshFinished);
	connect(&m_readWatcher, &QFutureWatcher<QVector<ScannedAlbum>>::finished, this, [this] {
		const QVector<ScannedAlbum> scanned = m_readWatcher.result();
		rememberSleeves(scanned);
		QVariantList read;
		for (const ScannedAlbum &album : scanned) {
			m_artworks->insert(album.album.folder, album.album.artwork);
			read.append(albumMap(album));
		}
		emit albumsRead(m_readFolder, read);
	});
}

AlbumListModel::~AlbumListModel()
{
	if (m_cancel)
		*m_cancel = true;
	m_watcher.waitForFinished();
	m_refreshWatcher.waitForFinished();
	m_readWatcher.waitForFinished();
}

int AlbumListModel::rowCount(const QModelIndex &parent) const
{
	return parent.isValid() ? 0 : int(m_shown.size());
}

QVariant AlbumListModel::data(const QModelIndex &index, int role) const
{
	if (!index.isValid() || index.row() >= m_shown.size())
		return {};
	const ScannedAlbum &scanned = shownAlbum(index.row());
	switch (role) {
	case KeyRole: return scanned.album.folder;
	case TitleRole: return scanned.album.title;
	case ArtistRole: return scanned.album.artist;
	case TrayColorRole: return scanned.tray.isValid() ? scanned.tray.name() : QString();
	case ArtworkUrlRole: return shownArtworkUrl(scanned.album);
	case TracksRole: return trackList(scanned.album);
	default: return {};
	}
}

QHash<int, QByteArray> AlbumListModel::roleNames() const
{
	return {{KeyRole, "key"}, {TitleRole, "title"}, {ArtistRole, "artist"}, {TrayColorRole, "trayColor"},
		{ArtworkUrlRole, "artworkUrl"}, {TracksRole, "tracks"}};
}

int AlbumListModel::count() const
{
	return int(m_shown.size());
}

bool AlbumListModel::scanning() const
{
	return m_watcher.isRunning();
}

QString AlbumListModel::folder() const
{
	return m_folder;
}

void AlbumListModel::scan(const QString &folder)
{
	if (m_cancel)
		*m_cancel = true;
	m_folder = folder;
	emit folderChanged();
	// PlayerWindow.scan clears the grid (grid.clear, albums = []): the grid stays blank while the folder is read,
	// never showing the folder opened before.
	beginResetModel();
	m_albums.clear();
	m_shown.clear();
	endResetModel();
	emit countChanged();
	auto cancel = std::make_shared<std::atomic_bool>(false);
	m_cancel = cancel;
	auto skipped = std::make_shared<QStringList>();
	m_scanSkipped = skipped;
	m_scanFound = 0;
	emit scanFoundChanged();
	// The count goes to this thread queued; a count from a cancelled scan is dropped when it arrives.
	const auto reportFound = [this, cancel](int found) {
		QMetaObject::invokeMethod(this, [this, cancel, found] {
			if (*cancel || cancel != m_cancel || found == m_scanFound)
				return;
			m_scanFound = found;
			emit scanFoundChanged();
		}, Qt::QueuedConnection);
	};
	m_watcher.setFuture(QtConcurrent::run([folder, cancel, skipped, reportFound] {
		QElapsedTimer sinceReport;
		const auto progress = [&sinceReport, &reportFound](int found) {
			if (sinceReport.isValid() && sinceReport.elapsed() < kScanProgressMs)
				return;
			sinceReport.start();
			reportFound(found);
		};
		QVector<ScannedAlbum> scanned;
		for (const Album &album : scanLibrary(folder, [cancel] { return bool(*cancel); }, skipped.get(), libraryCachePath(),
				progress))
			scanned.append({album, artworkTrayColor(album.artwork)});
		return scanned;
	}));
	emit scanningChanged();
}

void AlbumListModel::finished()
{
	// Only the latest scan's result is shown; a cancelled one finishes too, and is dropped here.
	if (!m_cancel || *m_cancel)
		return;
	m_skippedFolders = m_scanSkipped ? *m_scanSkipped : QStringList();
	beginResetModel();
	m_albums = m_watcher.result();
	rememberSleeves(m_albums);
	sortAlbums();
	filterAlbums();
	for (const ScannedAlbum &scanned : m_albums)
		m_artworks->insert(scanned.album.folder, scanned.album.artwork);
	endResetModel();
	emit countChanged();
	emit scanningChanged();
}

void AlbumListModel::setSortMode(const QString &mode)
{
	if (mode == m_sortMode)
		return;
	m_sortMode = mode;
	beginResetModel();
	sortAlbums();
	filterAlbums();
	endResetModel();
	emit sortModeChanged();
}

void AlbumListModel::setFilter(const QString &text)
{
	if (text == m_filter)
		return;
	m_filter = text;
	beginResetModel();
	filterAlbums();
	endResetModel();
	emit filterChanged();
	emit countChanged();
}

void AlbumListModel::filterAlbums()
{
	m_shown.clear();
	for (int index = 0; index < m_albums.size(); ++index) {
		const Album &album = m_albums.at(index).album;
		if (FolderSearch::textMatches(album.title, m_filter) || FolderSearch::textMatches(album.artist, m_filter))
			m_shown.append(index);
	}
}

void AlbumListModel::sortAlbums()
{
	// apply_album_sort: alphabetical is (natural title, natural folder); oldest and newest put dated albums first, by
	// the date's digits as one number, then alphabetical. Custom is the order the user dragged the albums into (the
	// folder's saved list of album folders); albums not in it come after, alphabetical.
	const bool custom = m_sortMode == kCustomSortMode;
	QHash<QString, int> positions;
	if (custom) {
		const QStringList saved = savedCustomOrder();
		for (int index = 0; index < saved.size(); ++index)
			positions.insert(saved.at(index), index);
	}
	const int unplaced = int(positions.size());
	const auto alphabetical = [](const Album &first, const Album &second) {
		if (naturalLess(first.title, second.title))
			return true;
		if (naturalLess(second.title, first.title))
			return false;
		return naturalLess(first.folder, second.folder);
	};
	const bool byDate = m_sortMode == QLatin1String("oldest") || m_sortMode == QLatin1String("newest");
	const int direction = m_sortMode == QLatin1String("oldest") ? 1 : -1;
	const auto dateNumber = [](const QString &date) {
		bool ok = false;
		const qlonglong number = QString(date).remove(QLatin1Char('-')).toLongLong(&ok);
		return ok ? number : 0;
	};
	std::stable_sort(m_albums.begin(), m_albums.end(), [&](const ScannedAlbum &first, const ScannedAlbum &second) {
		if (custom) {
			const int firstPosition = positions.value(first.album.folder, unplaced);
			const int secondPosition = positions.value(second.album.folder, unplaced);
			if (firstPosition != secondPosition)
				return firstPosition < secondPosition;
		}
		if (byDate) {
			const bool firstUndated = first.album.releaseDate.isEmpty();
			const bool secondUndated = second.album.releaseDate.isEmpty();
			if (firstUndated != secondUndated)
				return secondUndated;
			const qlonglong firstKey = direction * dateNumber(first.album.releaseDate);
			const qlonglong secondKey = direction * dateNumber(second.album.releaseDate);
			if (firstKey != secondKey)
				return firstKey < secondKey;
		}
		return alphabetical(first.album, second.album);
	});
}

QString AlbumListModel::customOrderKey() const
{
	const QString identity = QDir::cleanPath(m_folder).replace(QLatin1Char('\\'), QLatin1Char('/')).toCaseFolded();
	return kCustomOrderGroup + QLatin1Char('/')
		+ QString::fromLatin1(QCryptographicHash::hash(identity.toUtf8(), QCryptographicHash::Sha256).toHex());
}

QStringList AlbumListModel::savedCustomOrder() const
{
	QSettings settings(QStringLiteral("Album Drive"), QStringLiteral("Album Drive"));
	return settings.value(customOrderKey()).toStringList();
}

bool AlbumListModel::moveAlbum(int from, int to)
{
	// AlbumGrid.move_album: only in the custom order, between two shown albums.
	if (m_sortMode != kCustomSortMode || from == to || from < 0 || to < 0 || from >= m_shown.size()
			|| to >= m_shown.size())
		return false;
	const int moving = m_shown.at(from);
	const int beside = m_shown.at(to);
	// The album goes to the shown row it was dropped on: after that album when it moved down, before it when up
	// (QListWidget.takeItem then insertItem); albums the search hides keep their places among the rest.
	beginMoveRows({}, from, from, {}, to > from ? to + 1 : to);
	const ScannedAlbum album = m_albums.takeAt(moving);
	const int besideNow = beside > moving ? beside - 1 : beside;
	m_albums.insert(to > from ? besideNow + 1 : besideNow, album);
	filterAlbums();
	endMoveRows();
	// save_custom_order: every album's folder, in the order shown.
	QStringList folders;
	for (const ScannedAlbum &scanned : m_albums)
		folders.append(scanned.album.folder);
	QSettings settings(QStringLiteral("Album Drive"), QStringLiteral("Album Drive"));
	settings.setValue(customOrderKey(), folders);
	return true;
}

QVariantList AlbumListModel::trackList(const Album &album)
{
	QVariantList tracks;
	for (const Track &track : album.tracks) {
		tracks.append(QVariantMap{{QStringLiteral("path"), track.path}, {QStringLiteral("title"), track.title},
			{QStringLiteral("artist"), track.artist}, {QStringLiteral("number"), track.number},
			{QStringLiteral("disc"), track.disc}, {QStringLiteral("seconds"), track.seconds}});
	}
	return tracks;
}

QString AlbumListModel::shownArtworkUrl(const Album &album) const
{
	return album.artwork.isEmpty() ? m_sleeves->url(album.folder, artworkRevisions().value(album.folder))
		: artworkUrl(album.folder);
}

void AlbumListModel::rememberSleeves(const QVector<ScannedAlbum> &scanned)
{
	for (const ScannedAlbum &album : scanned)
		if (album.album.artwork.isEmpty())
			m_sleeves->remember(album.album.folder, album.album.title, album.album.folder);
}

QVariantMap AlbumListModel::albumMap(const ScannedAlbum &scanned) const
{
	return {{QStringLiteral("key"), scanned.album.folder}, {QStringLiteral("title"), scanned.album.title},
		{QStringLiteral("artist"), scanned.album.artist},
		{QStringLiteral("trayColor"), scanned.tray.isValid() ? scanned.tray.name() : QString()},
		{QStringLiteral("artworkUrl"), shownArtworkUrl(scanned.album)},
		{QStringLiteral("tracks"), trackList(scanned.album)}};
}

QVariantMap AlbumListModel::album(int row) const
{
	if (row < 0 || row >= m_shown.size())
		return {};
	return albumMap(shownAlbum(row));
}

void AlbumListModel::refreshFolder(const QString &folder)
{
	m_refreshWatcher.waitForFinished();
	m_refreshWatcher.setFuture(QtConcurrent::run([folder] {
		QVector<ScannedAlbum> scanned;
		for (const Album &album : scanLibrary(folder, {}, nullptr, libraryCachePath()))
			scanned.append({album, artworkTrayColor(album.artwork)});
		return scanned;
	}));
}

void AlbumListModel::refreshFinished()
{
	const QVector<ScannedAlbum> scanned = m_refreshWatcher.result();
	rememberSleeves(scanned);
	QStringList keys;
	bool shownChanged = false;
	for (const ScannedAlbum &album : scanned) {
		keys.append(album.album.folder);
		++artworkRevisions()[album.album.folder];
		m_refreshed.insert(album.album.folder, album);
		m_artworks->insert(album.album.folder, album.album.artwork);
		for (ScannedAlbum &existing : m_albums) {
			if (existing.album.folder == album.album.folder) {
				existing = album;
				shownChanged = true;
			}
		}
	}
	if (shownChanged) {
		beginResetModel();
		sortAlbums();
		filterAlbums();
		endResetModel();
		emit countChanged();
	}
	emit albumsRefreshed(keys);
}

void AlbumListModel::readAlbums(const QString &folder)
{
	m_readWatcher.waitForFinished();
	m_readFolder = folder;
	m_readWatcher.setFuture(QtConcurrent::run([folder] {
		QVector<ScannedAlbum> scanned;
		for (const Album &album : scanLibrary(folder, {}, nullptr, libraryCachePath()))
			scanned.append({album, artworkTrayColor(album.artwork)});
		return scanned;
	}));
}

QVariantMap AlbumListModel::refreshedAlbum(const QString &key) const
{
	const auto found = m_refreshed.constFind(key);
	return found == m_refreshed.constEnd() ? QVariantMap() : albumMap(found.value());
}

int AlbumListModel::rowOf(const QString &key) const
{
	for (int row = 0; row < m_shown.size(); ++row) {
		if (shownAlbum(row).album.folder == key)
			return row;
	}
	return -1;
}

QString AlbumListModel::artworkUrl(const QString &key)
{
	return QStringLiteral("image://artwork/") + QString::fromLatin1(QUrl::toPercentEncoding(key))
		+ QLatin1Char('/') + QString::number(artworkRevisions().value(key));
}
