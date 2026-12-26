// library.scan_library and the helpers it uses (natural_key, folder_art, folder_artist): finds album folders
// below a root, reads their tracks with TagLib and picks each album's title, artist, date and cover. Read only,
// and never follows symbolic links to folders. Checked against the Python app by tools/check_library_scan.py.
#pragma once

#include <QByteArray>
#include <QString>
#include <QStringList>
#include <QVector>
#include <functional>

struct Track {
	QString path;
	QString title;
	QString artist;
	QString album;
	int disc = 0;
	int number = 0;
	double seconds = 0;
	QString releaseDate;
};

struct Album {
	QString folder;
	QString title;
	QString artist;
	QVector<Track> tracks;
	QByteArray artwork;
	bool hasAlbumTitle = false;
	QString releaseDate;
};

// The extensions library.EXTENSIONS plays, lower case with the dot.
const QStringList &audioExtensions();

// library.natural_key as a comparison: digit runs compare as numbers and sort before text, text compares case-folded.
bool naturalLess(const QString &first, const QString &second);

// Albums sorted by natural title, then folder. cancelled is polled between folders and tracks. Folders that could not
// be listed are passed over; skipped, when given, gets why (as os.walk's onerror sees each). With a cachePath (see
// AlbumCache) an album whose files are unchanged since it was stored is read from there instead. progress, when given,
// is called (on the scanning thread) with the album folders found so far, each time the walk finds a new one.
QVector<Album> scanLibrary(const QString &root, const std::function<bool()> &cancelled = {},
	QStringList *skipped = nullptr, const QString &cachePath = {}, const std::function<void(int)> &progress = {});

// library.folder_art: the album's front cover file, empty if none is readable.
QByteArray folderArt(const QString &folder);

// read_track's art: the track's first readable embedded image, empty if none or larger than library.MAX_ART_BYTES.
QByteArray trackArt(const QString &path);

// library.folder_artist: the folder's parent's name, unless that is a library container or temporary folder.
QString folderArtist(const QString &folder);
