#include "library_scan.h"

#include "album_cache.h"
#include "case/artwork_image.h"
#include "tags/tag_fields.h"

#include <QDir>
#include <QFile>
#include <QCryptographicHash>
#include <QFileInfo>
#include <QHash>
#include <QRegularExpression>
#include <QSet>
#include <QtConcurrent/QtConcurrentMap>
#include <algorithm>
#include <optional>
#include <tuple>

#ifdef Q_OS_WIN
#define NOMINMAX
#include <windows.h>
#else
#include <cerrno>
#include <cstring>
#include <dirent.h>
#include <sys/stat.h>
#endif

namespace {

constexpr qsizetype kMaxArtBytes = 20 * 1024 * 1024;  // library.MAX_ART_BYTES
const QStringList kCoverExtensions = {QStringLiteral(".jpg"), QStringLiteral(".jpeg"), QStringLiteral(".png")};
const QString kUnknownArtist = QStringLiteral("Unknown artist");
const QString kVariousArtists = QStringLiteral("Various artists");

// pathlib's suffix: from the last dot, unless the name starts with it or ends with it.
QString pathSuffix(const QString &name)
{
	const qsizetype dot = name.lastIndexOf(QLatin1Char('.'));
	return dot > 0 && dot < name.size() - 1 ? name.mid(dot) : QString();
}

QString pathStem(const QString &name)
{
	const QString suffix = pathSuffix(name);
	return suffix.isEmpty() ? name : name.left(name.size() - suffix.size());
}

bool isAudioName(const QString &name)
{
	return audioExtensions().contains(pathSuffix(name).toLower());
}

// One part of library.natural_key: (0, int) for a digit run, (1, casefolded text) otherwise.
struct KeyPart {
	bool isNumber;
	QString text;  // the digits without leading zeros, or the case-folded text
};

QVector<KeyPart> naturalKey(const QString &value)
{
	// re.split(r'(\d+)') with Python's Unicode \d; str.isdigit() then tells the digit runs apart.
	static const QRegularExpression digits(QStringLiteral("\\d+"), QRegularExpression::UseUnicodePropertiesOption);
	QVector<KeyPart> parts;
	qsizetype position = 0;
	auto addText = [&parts](const QString &text) { parts.append({false, text.toCaseFolded()}); };
	QRegularExpressionMatchIterator matches = digits.globalMatch(value);
	while (matches.hasNext()) {
		const QRegularExpressionMatch match = matches.next();
		addText(value.mid(position, match.capturedStart() - position));
		QString number;
		for (const QChar character : match.captured())
			number += QChar(u'0' + character.digitValue());
		while (number.size() > 1 && number.front() == u'0')
			number.remove(0, 1);
		parts.append({true, number});
		position = match.capturedEnd();
	}
	addText(value.mid(position));
	return parts;
}

int compareKeyPart(const KeyPart &first, const KeyPart &second)
{
	if (first.isNumber != second.isNumber)
		return first.isNumber ? -1 : 1;  // (0, n) < (1, s)
	if (first.isNumber) {
		if (first.text.size() != second.text.size())
			return first.text.size() < second.text.size() ? -1 : 1;
	}
	// Python compares str by code point.
	return first.text.compare(second.text) < 0 ? -1 : (first.text == second.text ? 0 : 1);
}

int compareNatural(const QVector<KeyPart> &first, const QVector<KeyPart> &second)
{
	const qsizetype common = std::min(first.size(), second.size());
	for (qsizetype index = 0; index < common; ++index) {
		if (const int order = compareKeyPart(first[index], second[index]))
			return order;
	}
	return first.size() == second.size() ? 0 : (first.size() < second.size() ? -1 : 1);
}

// repr() of a path as Python's OSError shows it: in single quotes (double ones when it holds a single quote and no
// double one), backslashes doubled.
QString pythonPathRepr(const QString &path)
{
	QString escaped = path;
	escaped.replace(QLatin1Char('\\'), QStringLiteral("\\\\"));
	const bool doubleQuoted = escaped.contains(QLatin1Char('\'')) && !escaped.contains(QLatin1Char('"'));
	if (!doubleQuoted)
		escaped.replace(QLatin1Char('\''), QStringLiteral("\\'"));
	const QChar quote = doubleQuoted ? QLatin1Char('"') : QLatin1Char('\'');
	return quote + escaped + quote;
}

// os.walk's onerror: why a folder could not be listed, as str() of Python's OSError ("[Errno 13] Permission
// denied: '/path'"; on Windows "[WinError 5] Access is denied: 'C:\\path'"), or empty when it can be.
QString listingProblem(const QString &directory)
{
#ifdef Q_OS_WIN
	// os.scandir: FindFirstFileW on the folder's entries. Not checked on Windows yet.
	const QString pattern = QDir::toNativeSeparators(directory) + QStringLiteral("\\*");
	WIN32_FIND_DATAW found;
	const HANDLE search = FindFirstFileW(reinterpret_cast<LPCWSTR>(pattern.utf16()), &found);
	if (search != INVALID_HANDLE_VALUE) {
		FindClose(search);
		return {};
	}
	const DWORD error = GetLastError();
	if (error == ERROR_FILE_NOT_FOUND)
		return {};  // An empty folder (no entries at all) still lists.
	wchar_t *text = nullptr;
	FormatMessageW(FORMAT_MESSAGE_ALLOCATE_BUFFER | FORMAT_MESSAGE_FROM_SYSTEM | FORMAT_MESSAGE_IGNORE_INSERTS, nullptr,
		error, 0, reinterpret_cast<LPWSTR>(&text), 0, nullptr);
	QString message = text != nullptr ? QString::fromWCharArray(text).trimmed() : QString();
	LocalFree(text);
	// Python drops the system message's closing full stop.
	if (message.endsWith(QLatin1Char('.')))
		message.chop(1);
	return QStringLiteral("[WinError %1] %2: %3").arg(error).arg(message, pythonPathRepr(QDir::toNativeSeparators(directory)));
#else
	DIR *listing = opendir(QFile::encodeName(directory).constData());
	if (listing != nullptr) {
		closedir(listing);
		return {};
	}
	const int error = errno;
	return QStringLiteral("[Errno %1] %2: %3").arg(error).arg(QString::fromLocal8Bit(std::strerror(error)),
		pythonPathRepr(directory));
#endif
}

// The child folders of a directory as os.walk sees them, minus symbolic links, in natural order; and its files.
void listDirectory(const QString &directory, QStringList &folders, QStringList &files)
{
	QDir dir(directory);
	const QFileInfoList entries = dir.entryInfoList(QDir::AllEntries | QDir::Hidden | QDir::System | QDir::NoDotAndDotDot, QDir::NoSort);
	for (const QFileInfo &entry : entries) {
		if (entry.isDir() && !entry.isSymLink())
			folders.append(entry.fileName());
		else if (!entry.isDir())
			files.append(entry.fileName());
	}
	std::sort(folders.begin(), folders.end(), naturalLess);
}

const QRegularExpression &discFolderPattern()
{
	// library.DISC_FOLDER
	static const QRegularExpression pattern(QStringLiteral("^(?:disc|disk|cd)[ _.-]*(\\d+)(?:[ _.-]+.*)?$"),
		QRegularExpression::CaseInsensitiveOption | QRegularExpression::UseUnicodePropertiesOption);
	return pattern;
}

struct TrackEntry {
	QString path;
	int folderDisc;
};

// What the scan listed in one folder (Python's tree), for the stamp's walk.
struct FolderListing {
	QStringList folders;
	QStringList files;
};

// library_cache.CACHE_VERSION: a change in what the cache holds makes every stamp new.
constexpr int kCacheVersion = 2;

struct FileStamp {
	qint64 size = 0;
	qint64 modifiedNs = 0;
	qint64 changedNs = 0;  // POSIX st_ctime; on Windows the creation time, as Python's st_ctime there
};

bool statFile(const QString &path, FileStamp &stamp)
{
#ifdef Q_OS_WIN
	WIN32_FILE_ATTRIBUTE_DATA data;
	if (!GetFileAttributesExW(reinterpret_cast<LPCWSTR>(QDir::toNativeSeparators(path).utf16()), GetFileExInfoStandard, &data))
		return false;
	const auto join = [](DWORD high, DWORD low) { return qint64((quint64(high) << 32) | low); };
	constexpr qint64 kNsPerFileTimeTick = 100;
	stamp.size = join(data.nFileSizeHigh, data.nFileSizeLow);
	stamp.modifiedNs = join(data.ftLastWriteTime.dwHighDateTime, data.ftLastWriteTime.dwLowDateTime) * kNsPerFileTimeTick;
	stamp.changedNs = join(data.ftCreationTime.dwHighDateTime, data.ftCreationTime.dwLowDateTime) * kNsPerFileTimeTick;
#else
	struct stat status;
	if (stat(QFile::encodeName(path).constData(), &status) != 0)
		return false;
	constexpr qint64 kNsPerSecond = 1000000000;
	stamp.size = status.st_size;
	stamp.modifiedNs = qint64(status.st_mtim.tv_sec) * kNsPerSecond + status.st_mtim.tv_nsec;
	stamp.changedNs = qint64(status.st_ctim.tv_sec) * kNsPerSecond + status.st_ctim.tv_nsec;
#endif
	return true;
}

// library_cache.album_stamp: a hash of the size and times of the album's tracks and of the cover images in its
// tree (other albums inside it left out), without opening any of them. Empty when a file can't be read or the scan
// is cancelled: such an album is neither looked up nor stored.
QString albumStamp(const QString &folder, const QVector<TrackEntry> &entries, const QHash<QString, FolderListing> &tree,
	const std::function<bool()> &cancelled)
{
	QVector<QPair<QString, int>> files;
	for (const TrackEntry &entry : entries)
		files.append({entry.path, entry.folderDisc});
	QStringList pending = {folder};
	while (!pending.isEmpty()) {
		const QString directory = pending.takeLast();
		const FolderListing listing = tree.value(directory);
		if (directory != folder && !discFolderPattern().match(QFileInfo(directory).fileName()).hasMatch()
			&& std::any_of(listing.files.cbegin(), listing.files.cend(), isAudioName))
			continue;
		for (const QString &name : listing.files) {
			if (kCoverExtensions.contains(pathSuffix(name).toLower()))
				files.append({directory + QLatin1Char('/') + name, 0});
		}
		for (const QString &child : listing.folders)
			pending.append(directory + QLatin1Char('/') + child);
	}
	std::sort(files.begin(), files.end());
	QCryptographicHash hash(QCryptographicHash::Sha256);
	hash.addData(QByteArray::number(kCacheVersion));
	for (const auto &[path, disc] : files) {
		if (cancelled && cancelled())
			return {};
		FileStamp stamp;
		if (!statFile(path, stamp))
			return {};
		// Fields split by NUL, files by newline: neither is in a file name the scan lists.
		hash.addData(QByteArray(1, '\n') + path.toUtf8() + '\0' + QByteArray::number(disc) + '\0'
			+ QByteArray::number(stamp.size) + '\0' + QByteArray::number(stamp.modifiedNs) + '\0'
			+ QByteArray::number(stamp.changedNs));
	}
	return QString::fromLatin1(hash.result().toHex());
}

Album loadAlbum(const QString &folder, const QVector<TrackEntry> &entries, const std::function<bool()> &cancelled)
{
	Album album;
	album.folder = folder;
	QStringList albumArtists;
	QByteArray embedded;
	for (const TrackEntry &entry : entries) {
		if (cancelled && cancelled())
			return {};
		const TagReport report = readTags(entry.path);
		Track track;
		track.path = entry.path;
		if (report.opened) {
			track.title = report.library.value(QStringLiteral("title")).toString();
			track.artist = report.library.value(QStringLiteral("artist")).toString();
			track.album = report.library.value(QStringLiteral("album")).toString();
			track.releaseDate = report.library.value(QStringLiteral("release_date")).toString();
			track.number = report.library.value(QStringLiteral("number")).toInt();
			track.disc = report.library.value(QStringLiteral("disc")).toInt();
			track.seconds = std::max(0.0, report.library.value(QStringLiteral("seconds")).toDouble());
			const QString albumArtist = report.library.value(QStringLiteral("album_artist")).toString();
			if (!albumArtist.isEmpty())
				albumArtists.append(albumArtist);
			if (embedded.isEmpty() && report.artwork.size() <= kMaxArtBytes)
				embedded = report.artwork;
		} else {
			track.title = pathStem(QFileInfo(entry.path).fileName());  // a damaged file still plays
		}
		if (entry.folderDisc && !track.disc)
			track.disc = entry.folderDisc;
		album.tracks.append(track);
	}
	std::stable_sort(album.tracks.begin(), album.tracks.end(), [](const Track &first, const Track &second) {
		if (first.disc != second.disc)
			return first.disc < second.disc;
		if (first.number != second.number)
			return first.number < second.number;
		return naturalLess(QFileInfo(first.path).fileName(), QFileInfo(second.path).fileName());
	});
	QSet<QString> trackArtists;
	for (const Track &track : album.tracks) {
		if (!track.artist.isEmpty())
			trackArtists.insert(track.artist);
	}
	if (!albumArtists.isEmpty())
		album.artist = albumArtists.first();
	else if (trackArtists.size() == 1)
		album.artist = *trackArtists.cbegin();
	else if (!trackArtists.isEmpty())
		album.artist = kVariousArtists;
	else
		album.artist = folderArtist(folder);
	if (album.artist != kUnknownArtist && album.artist != kVariousArtists) {
		for (Track &track : album.tracks) {
			if (track.artist.isEmpty())
				track.artist = album.artist;
		}
	}
	album.artwork = !embedded.isEmpty() ? embedded : folderArt(folder);
	QString taggedTitle;
	for (const Track &track : album.tracks) {
		if (!track.album.trimmed().isEmpty()) {
			taggedTitle = track.album;
			break;
		}
	}
	album.hasAlbumTitle = !taggedTitle.isEmpty();
	album.title = album.hasAlbumTitle ? taggedTitle : QFileInfo(folder).fileName();
	for (const Track &track : album.tracks) {
		if (!track.releaseDate.isEmpty()) {
			album.releaseDate = track.releaseDate;
			break;
		}
	}
	if (album.releaseDate.isEmpty())
		album.releaseDate = libraryReleaseDate(QFileInfo(folder).fileName());
	return album;
}

} // namespace

const QStringList &audioExtensions()
{
	static const QStringList extensions = {QStringLiteral(".mp3"), QStringLiteral(".flac"), QStringLiteral(".ogg"),
		QStringLiteral(".opus"), QStringLiteral(".m4a"), QStringLiteral(".aac"), QStringLiteral(".wav"),
		QStringLiteral(".aif"), QStringLiteral(".aiff"), QStringLiteral(".wma")};
	return extensions;
}

bool naturalLess(const QString &first, const QString &second)
{
	return compareNatural(naturalKey(first), naturalKey(second)) < 0;
}

QString folderArtist(const QString &folder)
{
	static const QSet<QString> containers = {QStringLiteral("music"), QStringLiteral("artists"), QStringLiteral("albums"),
		QStringLiteral("soundtrack"), QStringLiteral("soundtracks"), QStringLiteral("various artists"),
		QStringLiteral("temp"), QStringLiteral("tmp")};
	static const QRegularExpression temporary(QStringLiteral("^tmp[a-z0-9_]{6,}$"), QRegularExpression::CaseInsensitiveOption);
	const QString candidate = QFileInfo(QFileInfo(folder).path()).fileName();
	if (candidate.isEmpty() || containers.contains(candidate.toCaseFolded()) || temporary.match(candidate).hasMatch())
		return kUnknownArtist;
	return candidate;
}

QByteArray trackArt(const QString &path)
{
	const TagReport report = readTags(path);
	return report.artwork.size() <= kMaxArtBytes ? report.artwork : QByteArray();
}

QByteArray folderArt(const QString &folder)
{
	static const QRegularExpression front(QStringLiteral("(?:^|[^a-z])front(?:cover)?(?:$|[^a-z])"));
	static const QRegularExpression otherArt(QStringLiteral("(?:^|[^a-z])(?:back|disc|disk|cd|label|sleeve|inlay)(?:$|[^a-z])"));
	static const QStringList artNames = [] {
		QStringList names;
		for (const char *name : {"cover", "folder", "front", "album art"})
			for (const char *extension : {"jpg", "png", "jpeg"})
				names.append(QStringLiteral("%1.%2").arg(QLatin1String(name), QLatin1String(extension)));
		return names;
	}();
	struct Candidate {
		int priority;
		int depth;
		QString relative;
		QString path;
	};
	QVector<Candidate> candidates;
	const QDir root(folder);
	// os.walk, top-down, depth first, children in natural order.
	QStringList pending = {folder};
	while (!pending.isEmpty()) {
		const QString directory = pending.takeLast();
		QStringList folders, files;
		listDirectory(directory, folders, files);
		const bool isAlbumRoot = directory == folder;
		if (!isAlbumRoot && !discFolderPattern().match(QFileInfo(directory).fileName()).hasMatch()
			&& std::any_of(files.cbegin(), files.cend(), isAudioName))
			continue;  // another album inside this one keeps its own art
		for (auto child = folders.crbegin(); child != folders.crend(); ++child)
			pending.append(directory + QLatin1Char('/') + *child);
		for (const QString &name : files) {
			if (name.startsWith(QLatin1Char('.')) || !kCoverExtensions.contains(pathSuffix(name).toLower()))
				continue;
			const QString stem = pathStem(name).toCaseFolded();
			int priority;
			if (front.match(stem).hasMatch() && !otherArt.match(stem).hasMatch())
				priority = 0;
			else if (artNames.contains(name.toCaseFolded()))
				priority = 1;
			else
				continue;
			const QString path = directory + QLatin1Char('/') + name;
			const QString relative = root.relativeFilePath(path);
			candidates.append({priority, int(relative.count(QLatin1Char('/'))) + 1, relative, path});
		}
	}
	std::sort(candidates.begin(), candidates.end(), [](const Candidate &first, const Candidate &second) {
		if (first.priority != second.priority)
			return first.priority < second.priority;
		if (first.depth != second.depth)
			return first.depth < second.depth;
		const int order = compareNatural(naturalKey(first.relative), naturalKey(second.relative));
		if (order)
			return order < 0;
		return first.path < second.path;
	});
	for (const Candidate &candidate : candidates) {
		QFile file(candidate.path);
		if (!file.open(QIODevice::ReadOnly))
			continue;
		const QByteArray artwork = file.read(kMaxArtBytes + 1);
		if (!artwork.isEmpty() && artwork.size() <= kMaxArtBytes && !decodeArtwork(artwork).isNull())
			return artwork;
	}
	return {};
}

QVector<Album> scanLibrary(const QString &root, const std::function<bool()> &cancelled, QStringList *skipped,
	const QString &cachePath, const std::function<void(int)> &progress)
{
	// Album folders in walk order, each with its tracks; a disc folder's tracks go to its parent.
	QStringList albumOrder;
	QHash<QString, QVector<TrackEntry>> groups;
	QHash<QString, FolderListing> tree;
	QStringList pending = {QDir::cleanPath(root)};
	while (!pending.isEmpty()) {
		if (cancelled && cancelled())
			return {};
		const QString directory = pending.takeLast();
		if (const QString problem = listingProblem(directory); !problem.isEmpty()) {
			if (skipped != nullptr)
				skipped->append(problem);
			continue;
		}
		QStringList folders, files;
		listDirectory(directory, folders, files);
		tree.insert(directory, {folders, files});
		for (auto child = folders.crbegin(); child != folders.crend(); ++child)
			pending.append(directory + QLatin1Char('/') + *child);
		QStringList paths;
		for (const QString &name : files) {
			if (isAudioName(name))
				paths.append(directory + QLatin1Char('/') + name);
		}
		if (paths.isEmpty())
			continue;
		std::sort(paths.begin(), paths.end(), naturalLess);
		const QRegularExpressionMatch disc = discFolderPattern().match(QFileInfo(directory).fileName());
		const QString albumFolder = disc.hasMatch() ? QFileInfo(directory).path() : directory;
		if (!groups.contains(albumFolder)) {
			albumOrder.append(albumFolder);
			if (progress)
				progress(int(albumOrder.size()));
		}
		for (const QString &path : paths)
			groups[albumFolder].append({path, disc.hasMatch() ? disc.captured(1).toInt() : 0});
	}
	// Albums are independent: reading them in parallel overlaps the file reads, as the Python app's thread pool does.
	// The cache is looked up and written on this thread only (a connection is tied to its thread).
	std::optional<AlbumCache> cache;
	if (!cachePath.isEmpty())
		cache.emplace(cachePath);
	const bool caching = cache && cache->isOpen();
	const QStringList stamps = !caching ? QStringList() : QtConcurrent::blockingMapped<QStringList>(albumOrder,
		[&groups, &tree, &cancelled](const QString &folder) { return albumStamp(folder, groups.value(folder), tree, cancelled); });
	if (cancelled && cancelled())
		return {};
	QVector<Album> albums(albumOrder.size());
	QVector<qsizetype> unread;
	for (qsizetype index = 0; index < albumOrder.size(); ++index) {
		if (!caching || !cache->load(albumOrder[index], stamps[index], albums[index]))
			unread.append(index);
	}
	const QVector<Album> read = QtConcurrent::blockingMapped<QVector<Album>>(unread,
		[&albumOrder, &groups, &cancelled](qsizetype index) {
			return loadAlbum(albumOrder[index], groups.value(albumOrder[index]), cancelled);
		});
	if (cancelled && cancelled())
		return {};
	for (qsizetype position = 0; position < unread.size(); ++position) {
		const qsizetype index = unread[position];
		albums[index] = read[position];
		if (caching && !albums[index].folder.isEmpty())
			cache->store(albums[index], stamps[index]);
	}
	albums.erase(std::remove_if(albums.begin(), albums.end(), [](const Album &album) { return album.folder.isEmpty(); }), albums.end());
	std::stable_sort(albums.begin(), albums.end(), [](const Album &first, const Album &second) {
		const int byTitle = compareNatural(naturalKey(first.title), naturalKey(second.title));
		if (byTitle)
			return byTitle < 0;
		return naturalLess(first.folder, second.folder);
	});
	return albums;
}
