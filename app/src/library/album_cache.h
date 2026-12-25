// library_cache.AlbumCache: a disposable SQLite file of each album's tags and cover, keyed by the album folder and a
// stamp of its files (see scanLibrary), so a second scan of an unchanged album reads no audio file. A connection
// belongs to the thread that made it: make, use and drop an AlbumCache on one thread.
#pragma once

#include "library_scan.h"

#include <QString>

// settings_store.library_cache_path for the native settings format: CacheLocation/album-cache.sqlite3.
QString libraryCachePath();

class AlbumCache
{
public:
	explicit AlbumCache(const QString &path);
	~AlbumCache();
	AlbumCache(const AlbumCache &) = delete;
	AlbumCache &operator=(const AlbumCache &) = delete;

	bool isOpen() const { return m_open; }
	// The album stored for folder under stamp, or false (album untouched) when there is none or it can't be read.
	bool load(const QString &folder, const QString &stamp, Album &album);
	// Stored at once in a transaction kept open until the cache is dropped (Python commits at close).
	void store(const Album &album, const QString &stamp);

private:
	QString m_connection;
	bool m_open = false;
	bool m_inTransaction = false;
};
