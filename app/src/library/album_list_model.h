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
	Q_PROPERTY(QString folder READ folder NOTIFY folderChanged)
	// PlayerWindow.apply_album_sort's modes: alphabetical, oldest, newest or custom.
	Q_PROPERTY(QString sortMode READ sortMode WRITE setSortMode NOTIFY sortModeChanged)

public:
	enum Role {
		KeyRole = Qt::UserRole + 1,
		TitleRole,
		ArtistRole,
		TrayColorRole,
		ArtworkUrlRole,
		TracksRole,
	};

	explicit AlbumListModel(ArtworkStore *artworks, QObject *parent = nullptr);
	~AlbumListModel() override;

	int rowCount(const QModelIndex &parent = {}) const override;
	QVariant data(const QModelIndex &index, int role) const override;
	QHash<int, QByteArray> roleNames() const override;

	int count() const;
	bool scanning() const;
	QString folder() const;
	QString sortMode() const { return m_sortMode; }
	void setSortMode(const QString &mode);

	// Scans folder and shows its albums; an older scan still running is cancelled and its result dropped.
	Q_INVOKABLE void scan(const QString &folder);
	// One album's data, as the album view and now playing need it: key, title, artist, trayColor, artworkUrl, tracks.
	Q_INVOKABLE QVariantMap album(int row) const;
	// The row of the album with this key, or -1.
	Q_INVOKABLE int rowOf(const QString &key) const;

	// The image provider's address for an album's cover.
	static QString artworkUrl(const QString &key);

signals:
	void countChanged();
	void scanningChanged();
	void folderChanged();
	void sortModeChanged();

private:
	void finished();
	// Puts m_albums in the sort mode's order (the model is reset around it by the caller).
	void sortAlbums();

	ArtworkStore *m_artworks;
	QVector<ScannedAlbum> m_albums;
	QString m_folder;
	QString m_sortMode = QStringLiteral("newest");
	QFutureWatcher<QVector<ScannedAlbum>> m_watcher;
	std::shared_ptr<std::atomic_bool> m_cancel;
};
