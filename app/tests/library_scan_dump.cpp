// Reads one folder path from standard input, scans it like the app (library/library_scan.h) and prints the albums
// as one JSON document, for tools/check_library_scan.py. A second line, when given, is an album cache file to scan
// with (library/album_cache.h); without one it writes nothing but standard output.
#include "library/library_scan.h"

#include <QCryptographicHash>
#include <QGuiApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QTextStream>

int main(int argc, char **argv)
{
	QGuiApplication app(argc, argv);  // image plugins, for checking that covers decode
	QTextStream input(stdin);
	const QString root = input.readLine();
	const QString cachePath = input.readLine();
	QJsonArray albums;
	for (const Album &album : scanLibrary(root, {}, nullptr, cachePath)) {
		QJsonArray tracks;
		for (const Track &track : album.tracks) {
			tracks.append(QJsonObject{{QStringLiteral("path"), track.path}, {QStringLiteral("title"), track.title},
				{QStringLiteral("artist"), track.artist}, {QStringLiteral("album"), track.album},
				{QStringLiteral("disc"), track.disc}, {QStringLiteral("number"), track.number},
				{QStringLiteral("seconds"), track.seconds}, {QStringLiteral("release_date"), track.releaseDate}});
		}
		albums.append(QJsonObject{{QStringLiteral("folder"), album.folder}, {QStringLiteral("title"), album.title},
			{QStringLiteral("artist"), album.artist}, {QStringLiteral("has_album_title"), album.hasAlbumTitle},
			{QStringLiteral("release_date"), album.releaseDate},
			{QStringLiteral("artwork"), QString::fromLatin1(QCryptographicHash::hash(album.artwork, QCryptographicHash::Md5).toHex())},
			{QStringLiteral("tracks"), tracks}});
	}
	QTextStream(stdout) << QJsonDocument(albums).toJson(QJsonDocument::Indented);
	return 0;
}
