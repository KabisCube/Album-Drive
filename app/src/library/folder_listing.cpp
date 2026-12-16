#include "folder_listing.h"

#include <QDir>
#include <QFileInfo>

#include <algorithm>

namespace {
// music_folders.home_directory: on Android, Path.home() is the app's private folder; people mean the shared storage.
const QString kAndroidSharedStorage = QStringLiteral("/storage/emulated/0");
const QString kAndroidStoragePrefix = QStringLiteral("/storage/");
const QString kMusicFolderName = QStringLiteral("Music");
const QChar kHiddenPrefix = QLatin1Char('.');
const QChar kHomeShorthand = QLatin1Char('~');
}  // namespace

FolderListing::FolderListing(QObject *parent)
	: QObject(parent)
{
}

QString FolderListing::homeFolder()
{
#ifdef Q_OS_ANDROID
	return kAndroidSharedStorage;
#else
	return QDir::cleanPath(QDir::homePath());
#endif
}

QString FolderListing::musicFolder()
{
	return homeFolder() + QLatin1Char('/') + kMusicFolderName;
}

QVariantMap FolderListing::subfolders(const QString &folder) const
{
	const QFileInfo info(folder);
	if (!info.isDir() || !info.isReadable())
		return {{QStringLiteral("readable"), false}, {QStringLiteral("folders"), QStringList()}};
	// Hidden and system entries are listed too, as Path.iterdir lists them; only dot names are left out.
	QStringList names = QDir(folder).entryList(QDir::Dirs | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System);
	names.erase(std::remove_if(names.begin(), names.end(),
		[](const QString &name) { return name.startsWith(kHiddenPrefix); }), names.end());
	// sorted(key=str.casefold): stable, by the case-folded names.
	std::stable_sort(names.begin(), names.end(),
		[](const QString &first, const QString &second) { return first.toCaseFolded() < second.toCaseFolded(); });
	return {{QStringLiteral("readable"), true}, {QStringLiteral("folders"), names}};
}

bool FolderListing::isFolder(const QString &path) const
{
	return QFileInfo(path).isDir();
}

QString FolderListing::parentFolder(const QString &folder) const
{
	QDir directory(folder);
	return directory.cdUp() ? QDir::cleanPath(directory.absolutePath()) : QDir::cleanPath(folder);
}

QString FolderListing::typedPath(const QString &text, const QString &shownFolder) const
{
	QString path = QDir::fromNativeSeparators(text.trimmed());
	// os.path.expanduser: a leading ~ alone or before a separator is the home folder.
	if (path == kHomeShorthand || path.startsWith(kHomeShorthand + QLatin1Char('/')))
		path = QDir::homePath() + path.mid(1);
	if (QDir::isRelativePath(path))
		path = shownFolder + QLatin1Char('/') + path;
	return QDir::cleanPath(path);
}

QString FolderListing::pickerStart(const QString &current) const
{
	QString start = current.isEmpty() ? musicFolder() : current;
#ifdef Q_OS_ANDROID
	if (!start.startsWith(kAndroidStoragePrefix))
		start = musicFolder();
	if (!isFolder(start))
		start = kAndroidSharedStorage;
#else
	if (!isFolder(start))
		start = QDir::cleanPath(QDir::homePath());
#endif
	return start;
}

QString FolderListing::shownPath(const QString &path) const
{
	return QDir::toNativeSeparators(path);
}
