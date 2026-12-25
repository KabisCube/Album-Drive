#include "folder_listing.h"

#include <QDesktopServices>
#include <QDir>
#include <QFileInfo>
#include <QProcess>
#include <QUrl>

#include <algorithm>

#ifdef Q_OS_ANDROID
#include <QJniObject>
#endif

namespace {
// music_folders.home_directory: on Android, Path.home() is the app's private folder; people mean the shared storage.
const QString kAndroidSharedStorage = QStringLiteral("/storage/emulated/0");
const QString kAndroidStoragePrefix = QStringLiteral("/storage/");
const QString kMusicFolderName = QStringLiteral("Music");
const QChar kHiddenPrefix = QLatin1Char('.');
const QChar kHomeShorthand = QLatin1Char('~');
#ifdef Q_OS_ANDROID
// Android 11 (API 30): all-files access replaces reading shared storage.
constexpr jint kAllFilesAccessSdk = 30;
#endif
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

QVariantMap FolderListing::filesWithSuffixes(const QString &folder, const QStringList &suffixes) const
{
	const QFileInfo info(folder);
	if (!info.isDir() || !info.isReadable())
		return {{QStringLiteral("readable"), false}, {QStringLiteral("files"), QStringList()}};
	QStringList names = QDir(folder).entryList(QDir::Files | QDir::Hidden | QDir::System);
	names.erase(std::remove_if(names.begin(), names.end(), [&suffixes](const QString &name) {
		return name.startsWith(kHiddenPrefix) || !suffixes.contains(QLatin1Char('.') + QFileInfo(name).suffix().toLower());
	}), names.end());
	std::stable_sort(names.begin(), names.end(),
		[](const QString &first, const QString &second) { return first.toCaseFolded() < second.toCaseFolded(); });
	return {{QStringLiteral("readable"), true}, {QStringLiteral("files"), names}};
}

bool FolderListing::isFileWithSuffix(const QString &path, const QStringList &suffixes) const
{
	const QFileInfo info(path);
	return info.isFile() && suffixes.contains(QLatin1Char('.') + info.suffix().toLower());
}

QString FolderListing::imagePickerStart(const QString &folder) const
{
	if (isFolder(folder))
		return QDir::cleanPath(folder);
#ifdef Q_OS_ANDROID
	const QString pictures = kAndroidSharedStorage + QStringLiteral("/Pictures");
	return isFolder(pictures) ? pictures : kAndroidSharedStorage;
#else
	return QDir::cleanPath(QDir::homePath());
#endif
}

bool FolderListing::isFolder(const QString &path) const
{
	return QFileInfo(path).isDir();
}

bool FolderListing::isFile(const QString &path) const
{
	return QFileInfo(path).isFile();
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

QString FolderListing::openInFileManager(const QString &folder, const QString &selectedFile) const
{
	if (folder.isEmpty())
		return {};
	if (!QFileInfo(folder).isDir())
		return QStringLiteral("The folder is no longer available.");
#ifdef Q_OS_WIN
	// explorer.exe /select,"path" selects the file; its quoting is unusual, so the arguments are passed as they are.
	if (!selectedFile.isEmpty() && QFileInfo(selectedFile).isFile()) {
		QProcess explorer;
		explorer.setProgram(QStringLiteral("explorer.exe"));
		explorer.setNativeArguments(QStringLiteral("/select,\"%1\"").arg(QDir::toNativeSeparators(selectedFile)));
		if (!explorer.startDetached())
			return QStringLiteral("Could not open the file manager.");
		return {};
	}
	if (!QProcess::startDetached(QStringLiteral("explorer.exe"), {QDir::toNativeSeparators(folder)}))
		return QStringLiteral("Could not open the file manager.");
	return {};
#else
	Q_UNUSED(selectedFile);
	if (!QDesktopServices::openUrl(QUrl::fromLocalFile(folder)))
		return QStringLiteral("Could not open the file manager.");
	return {};
#endif
}

QString FolderListing::fileManagerLabel() const
{
#ifdef Q_OS_WIN
	return QStringLiteral("Open in Windows Explorer");
#else
	return QStringLiteral("Open in file manager");
#endif
}

bool FolderListing::hasFileManager() const
{
#ifdef Q_OS_ANDROID
	return false;
#else
	return true;
#endif
}

bool FolderListing::allFilesAccess() const
{
#ifdef Q_OS_ANDROID
	if (QJniObject::getStaticField<jint>("android/os/Build$VERSION", "SDK_INT") < kAllFilesAccessSdk)
		return true;
	return QJniObject::callStaticMethod<jboolean>("android/os/Environment", "isExternalStorageManager", "()Z");
#else
	return true;
#endif
}
