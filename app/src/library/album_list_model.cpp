#include "album_list_model.h"

#include "case/tray_color.h"

#include <QUrl>
#include <QtConcurrent/QtConcurrentRun>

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

AlbumListModel::AlbumListModel(ArtworkStore *artworks, QObject *parent)
	: QAbstractListModel(parent), m_artworks(artworks)
{
	connect(&m_watcher, &QFutureWatcher<QVector<ScannedAlbum>>::finished, this, &AlbumListModel::finished);
}

AlbumListModel::~AlbumListModel()
{
	if (m_cancel)
		*m_cancel = true;
	m_watcher.waitForFinished();
}

int AlbumListModel::rowCount(const QModelIndex &parent) const
{
	return parent.isValid() ? 0 : int(m_albums.size());
}

QVariant AlbumListModel::data(const QModelIndex &index, int role) const
{
	if (!index.isValid() || index.row() >= m_albums.size())
		return {};
	const ScannedAlbum &scanned = m_albums.at(index.row());
	switch (role) {
	case KeyRole: return scanned.album.folder;
	case TitleRole: return scanned.album.title;
	case ArtistRole: return scanned.album.artist;
	case TrayColorRole: return scanned.tray.isValid() ? scanned.tray.name() : QString();
	case ArtworkUrlRole: return scanned.album.artwork.isEmpty() ? QString() : artworkUrl(scanned.album.folder);
	case TracksRole: {
		QVariantList tracks;
		for (const Track &track : scanned.album.tracks) {
			tracks.append(QVariantMap{{QStringLiteral("path"), track.path}, {QStringLiteral("title"), track.title},
				{QStringLiteral("artist"), track.artist}, {QStringLiteral("number"), track.number},
				{QStringLiteral("disc"), track.disc}, {QStringLiteral("seconds"), track.seconds}});
		}
		return tracks;
	}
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
	return int(m_albums.size());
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
	auto cancel = std::make_shared<std::atomic_bool>(false);
	m_cancel = cancel;
	m_watcher.setFuture(QtConcurrent::run([folder, cancel] {
		QVector<ScannedAlbum> scanned;
		for (const Album &album : scanLibrary(folder, [cancel] { return bool(*cancel); }))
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
	beginResetModel();
	m_albums = m_watcher.result();
	for (const ScannedAlbum &scanned : m_albums)
		m_artworks->insert(scanned.album.folder, scanned.album.artwork);
	endResetModel();
	emit countChanged();
	emit scanningChanged();
}

QVariantMap AlbumListModel::album(int row) const
{
	if (row < 0 || row >= m_albums.size())
		return {};
	const QModelIndex at = index(row);
	return {{QStringLiteral("key"), data(at, KeyRole)}, {QStringLiteral("title"), data(at, TitleRole)},
		{QStringLiteral("artist"), data(at, ArtistRole)}, {QStringLiteral("trayColor"), data(at, TrayColorRole)},
		{QStringLiteral("artworkUrl"), data(at, ArtworkUrlRole)}, {QStringLiteral("tracks"), data(at, TracksRole)}};
}

int AlbumListModel::rowOf(const QString &key) const
{
	for (int row = 0; row < m_albums.size(); ++row) {
		if (m_albums.at(row).album.folder == key)
			return row;
	}
	return -1;
}

QString AlbumListModel::artworkUrl(const QString &key)
{
	return QStringLiteral("image://artwork/") + QString::fromLatin1(QUrl::toPercentEncoding(key));
}
