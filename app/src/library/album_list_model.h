// The albums of the folder being browsed, for the album grid: scanned on a worker thread (library_scan.h), each with
// its tray colour (tray_color.h) worked out there too, so the window never waits for the disk.
#pragma once

#include "library/library_scan.h"

#include <QAbstractListModel>
#include <QColor>
#include <QFutureWatcher>
#include <QHash>
#include <QMutex>

// Cover bytes by album key (its folder), shared with the image provider, which runs on Qt Quick's loader threads.
class SleeveStore;

class ArtworkStore
{
public:
	void replace(const QHash<QString, QByteArray> &artworks);
	void insert(const QString &key, const QByteArray &artwork);
	QByteArray artwork(const QString &key) const;

private:
	mutable QMutex m_mutex;
	QHash<QString, QByteArray> m_artworks;
};

struct ScannedAlbum {
	Album album;
	QColor tray;  // invalid: the default dark tray
};

class AlbumListModel : public QAbstractListModel
{
	Q_OBJECT
	Q_PROPERTY(int count READ count NOTIFY countChanged)
	Q_PROPERTY(bool scanning READ scanning NOTIFY scanningChanged)
	// Scanner.progress: the album folders the running scan has found so far (0 before the first), at most every
	// kScanProgressMs, as the Python app's count label shows them.
	Q_PROPERTY(int scanFound READ scanFound NOTIFY scanFoundChanged)
	Q_PROPERTY(QString folder READ folder NOTIFY folderChanged)
	// The last finished scan's folders that could not be listed (why, as Python's OSError reads), for the status bar.
	Q_PROPERTY(QStringList skippedFolders READ skippedFolders NOTIFY scanningChanged)
	// PlayerWindow.apply_album_sort's modes: alphabetical, oldest, newest or custom.
	Q_PROPERTY(QString sortMode READ sortMode WRITE setSortMode NOTIFY sortModeChanged)
	// The album view's search (its right-click menu): only the albums whose title or artist holds this text show;
	// empty shows them all. count is how many show.
	Q_PROPERTY(QString filter READ filter WRITE setFilter NOTIFY filterChanged)

public:
	enum Role {
		KeyRole = Qt::UserRole + 1,
		TitleRole,
		ArtistRole,
		TrayColorRole,
		ArtworkUrlRole,
		TracksRole,
	};

	// sleeves: where the albums without art are remembered, for their handwritten sleeves.
	AlbumListModel(ArtworkStore *artworks, SleeveStore *sleeves, QObject *parent = nullptr);
	~AlbumListModel() override;

	int rowCount(const QModelIndex &parent = {}) const override;
	QVariant data(const QModelIndex &index, int role) const override;
	QHash<int, QByteArray> roleNames() const override;

	int count() const;
	bool scanning() const;
	int scanFound() const { return m_scanFound; }
	QString folder() const;
	QStringList skippedFolders() const { return m_skippedFolders; }
	QString sortMode() const { return m_sortMode; }
	void setSortMode(const QString &mode);
	QString filter() const { return m_filter; }
	void setFilter(const QString &text);

	// Scans folder and shows its albums; an older scan still running is cancelled and its result dropped.
	Q_INVOKABLE void scan(const QString &folder);
	// One album's data, as the album view and now playing need it: key, title, artist, trayColor, artworkUrl, tracks.
	// An album without art has its handwritten sleeve's address (SleeveStore::url) as its artworkUrl.
	Q_INVOKABLE QVariantMap album(int row) const;
	// The row of the album with this key, or -1.
	Q_INVOKABLE int rowOf(const QString &key) const;

	// refresh_metadata: reads the albums in folder again (after their tags were saved) and puts them in place of
	// the ones shown, in the sort's order; albumsRefreshed gives their keys, and refreshedAlbum their data even
	// when they are not in the grid (the playing album may be from another folder).
	Q_INVOKABLE void refreshFolder(const QString &folder);
	Q_INVOKABLE QVariantMap refreshedAlbum(const QString &key) const;
	// AlbumGrid.move_album and save_custom_order: in the custom order, moves the shown album at row from to row to
	// (a drop on another album) and saves the folder's order. False, and nothing moves, in another sort.
	Q_INVOKABLE bool moveAlbum(int from, int to);
	// The shown folder's saved custom order: its album folders, as moveAlbum saved them.
	Q_INVOKABLE QStringList savedCustomOrder() const;
	// restore_last_session's Scanner: reads the albums in folder (the saved session's album) without showing them;
	// albumsRead gives their data (as album() does) once they are in.
	Q_INVOKABLE void readAlbums(const QString &folder);

	// The image provider's address for an album's cover: the percent-encoded key, then "/" and the cover's
	// revision, which refreshFolder raises, so that a cover changed by the tag editor gets a new address and no
	// image cache keeps the old picture. ArtworkImages reads the key before the "/".
	static QString artworkUrl(const QString &key);

signals:
	void countChanged();
	void scanningChanged();
	void scanFoundChanged();
	void folderChanged();
	void sortModeChanged();
	void filterChanged();
	void albumsRefreshed(const QStringList &keys);
	void albumsRead(const QString &folder, const QVariantList &read);

private:
	void finished();
	void refreshFinished();
	QVariantMap albumMap(const ScannedAlbum &scanned) const;
	// The cover's address, or the handwritten sleeve's for an album without art.
	QString shownArtworkUrl(const Album &album) const;
	// Remembers the albums without art for their sleeves.
	void rememberSleeves(const QVector<ScannedAlbum> &scanned);
	static QVariantList trackList(const Album &album);
	// Puts m_albums in the sort mode's order (the model is reset around it by the caller).
	void sortAlbums();
	// The settings key of the shown folder's custom order (PlayerWindow.custom_order_key).
	QString customOrderKey() const;
	// Picks the rows that show (m_shown) from m_albums by the filter (the model is reset around it by the caller).
	void filterAlbums();
	const ScannedAlbum &shownAlbum(int row) const { return m_albums.at(m_shown.at(row)); }

	ArtworkStore *m_artworks;
	SleeveStore *m_sleeves;
	QVector<ScannedAlbum> m_albums;
	QStringList m_skippedFolders;
	int m_scanFound = 0;
	std::shared_ptr<QStringList> m_scanSkipped;
	// The rows that show: indexes into m_albums, in its order.
	QVector<int> m_shown;
	QString m_filter;
	QString m_folder;
	QString m_sortMode = QStringLiteral("newest");
	QFutureWatcher<QVector<ScannedAlbum>> m_watcher;
	QFutureWatcher<QVector<ScannedAlbum>> m_refreshWatcher;
	QFutureWatcher<QVector<ScannedAlbum>> m_readWatcher;
	QString m_readFolder;
	QHash<QString, ScannedAlbum> m_refreshed;
	std::shared_ptr<std::atomic_bool> m_cancel;
};
