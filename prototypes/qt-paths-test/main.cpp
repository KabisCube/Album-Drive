// Checks which layers of a Qt/TagLib/FFmpeg rewrite open the awkward Windows folders that the app reaches through
// '\\?\' paths (src/file_paths.py): trailing dot or space, device names, paths over MAX_PATH, non-ASCII names.
// Each folder (made by make_folders.py, listed in manifest.txt) is tried with Qt's own path form ("C:/a/b") and with
// the '\\?\' form. Only the copies in the output folder are read or written.
// Usage: paths_test <folder with manifest.txt>             run the checks
//        paths_test explorer <folder with manifest.txt>    show the first file of each case selected in Explorer

#include <QCoreApplication>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QMediaPlayer>
#include <QSaveFile>
#include <QThread>
#include <QUrl>

#include <taglib/fileref.h>
#include <taglib/tag.h>

#include <windows.h>
#include <shlobj.h>

#include <fcntl.h>
#include <io.h>

#include <cstdio>
#include <functional>

namespace {

constexpr int kLoadTimeoutMs = 10000;
constexpr int kPollMs = 10;
constexpr int kExpectedMusicFiles = 2;
const QString kExtendedPrefix = QStringLiteral("\\\\?\\");
const QString kWriteTestName = QStringLiteral("write test.txt");
const QString kTestComment = QStringLiteral("paths test comment");

struct Case {
	QString name;
	QString folder;
};

void print(const QString &text)
{
	std::printf("%s\n", text.toUtf8().constData());
	std::fflush(stdout);
}

QList<Case> readManifest(const QString &root)
{
	QList<Case> cases;
	QFile manifest(QDir(root).filePath(QStringLiteral("manifest.txt")));
	if (!manifest.open(QIODevice::ReadOnly | QIODevice::Text))
		return cases;
	for (const QString &line : QString::fromUtf8(manifest.readAll()).split(QLatin1Char('\n'), Qt::SkipEmptyParts)) {
		const QStringList fields = line.split(QLatin1Char('\t'));
		cases.append({fields.value(0), fields.value(1)});
	}
	return cases;
}

QString inForm(const QString &nativePath, bool extended)
{
	return extended ? kExtendedPrefix + nativePath : QDir::fromNativeSeparators(nativePath);
}

TagLib::FileName tagLibName(const QString &path)
{
	return TagLib::FileName(reinterpret_cast<const wchar_t *>(path.utf16()));
}

bool qtLists(const QString &folder)
{
	const QFileInfo info(folder);
	const QString name = QFileInfo(QDir::fromNativeSeparators(folder)).fileName();
	return QDir(info.absolutePath()).entryList(QDir::Dirs | QDir::NoDotAndDotDot).contains(name);
}

QStringList musicFiles(const QString &folder)
{
	QStringList paths;
	const QDir directory(folder);
	for (const QString &name : directory.entryList(QDir::Files))
		paths.append(directory.filePath(name));
	return paths;
}

bool qtReads(const QString &file)
{
	QFile input(file);
	return input.open(QIODevice::ReadOnly) && input.readAll().size() == QFileInfo(file).size() && input.size() > 0;
}

bool qtWrites(const QString &folder)
{
	const QString path = QDir(folder).filePath(kWriteTestName);
	QSaveFile output(path);
	if (!output.open(QIODevice::WriteOnly) || output.write("test") < 0 || !output.commit())
		return false;
	return QFile::remove(path);
}

bool tagLibReads(const QString &file)
{
	const TagLib::FileRef reference(tagLibName(file));
	return !reference.isNull() && reference.tag() && reference.audioProperties() && reference.audioProperties()->lengthInMilliseconds() > 0;
}

bool tagLibSaves(const QString &file)
{
	{
		TagLib::FileRef reference(tagLibName(file));
		if (reference.isNull())
			return false;
		reference.tag()->setComment(TagLib::String(kTestComment.toStdWString()));
		if (!reference.save())
			return false;
	}
	const TagLib::FileRef reread(tagLibName(file));
	return !reread.isNull() && QString::fromStdWString(reread.tag()->comment().toWString()) == kTestComment;
}

int win32FileCount(const QString &folder)
{
	const QString pattern = QDir::toNativeSeparators(folder) + QStringLiteral("\\*");
	WIN32_FIND_DATAW found{};
	HANDLE search = FindFirstFileExW(reinterpret_cast<LPCWSTR>(pattern.utf16()), FindExInfoBasic, &found,
		FindExSearchNameMatch, nullptr, 0);
	if (search == INVALID_HANDLE_VALUE)
		return 0;
	int count = 0;
	do {
		if (!(found.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY))
			++count;
	} while (FindNextFileW(search, &found));
	FindClose(search);
	return count;
}

// Opens the file with Win32 (which takes the path exactly as given) and wraps the handle in a QFile.
bool openThroughWin32(const QString &file, QFile &wrapper)
{
	const QString native = QDir::toNativeSeparators(file);
	HANDLE handle = CreateFileW(reinterpret_cast<LPCWSTR>(native.utf16()), GENERIC_READ, FILE_SHARE_READ, nullptr,
		OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
	if (handle == INVALID_HANDLE_VALUE)
		return false;
	const int descriptor = _open_osfhandle(reinterpret_cast<intptr_t>(handle), _O_RDONLY | _O_BINARY);
	if (descriptor < 0) {
		CloseHandle(handle);
		return false;
	}
	if (!wrapper.open(descriptor, QIODevice::ReadOnly, QFileDevice::AutoCloseHandle)) {
		_close(descriptor);
		return false;
	}
	return true;
}

bool win32HandleReads(const QString &file)
{
	QFile wrapper;
	return openThroughWin32(file, wrapper) && wrapper.size() > 0 && wrapper.readAll().size() == wrapper.size();
}

bool waitForLoaded(QMediaPlayer &player)
{
	QElapsedTimer timer;
	timer.start();
	while (player.mediaStatus() != QMediaPlayer::LoadedMedia && player.error() == QMediaPlayer::NoError
			&& player.mediaStatus() != QMediaPlayer::InvalidMedia && timer.elapsed() < kLoadTimeoutMs) {
		QCoreApplication::processEvents();
		QThread::msleep(kPollMs);
	}
	return player.mediaStatus() == QMediaPlayer::LoadedMedia && player.duration() > 0;
}

bool ffmpegLoadsDevice(const QString &file)
{
	QFile wrapper;
	if (!openThroughWin32(file, wrapper))
		return false;
	QMediaPlayer player;
	player.setSourceDevice(&wrapper, QUrl::fromLocalFile(QFileInfo(file).fileName()));
	return waitForLoaded(player);
}

bool ffmpegLoads(const QString &file)
{
	QMediaPlayer player;
	player.setSource(QUrl::fromLocalFile(QDir::fromNativeSeparators(file)));
	return waitForLoaded(player);
}

int runChecks(const QList<Case> &cases)
{
	QStringList fileNames;
	for (const QString &path : musicFiles(cases.value(0).folder))
		fileNames.append(QFileInfo(path).fileName());
	int failures = 0;
	for (const Case &testCase : cases) {
		for (const bool extended : {false, true}) {
			const QString folder = inForm(testCase.folder, extended);
			const QStringList files = musicFiles(folder);
			// Built by hand, not from Qt's listing, so TagLib and FFmpeg are tried even where Qt fails.
			const QString first = folder + (extended ? QStringLiteral("\\") : QStringLiteral("/")) + fileNames.value(0);
			const QList<QPair<QString, std::function<bool()>>> checks = {
				{QStringLiteral("Qt lists it"), [&] { return qtLists(folder); }},
				{QStringLiteral("Qt isDir"), [&] { return QFileInfo(folder).isDir(); }},
				{QStringLiteral("Qt lists files"), [&] { return files.size() == kExpectedMusicFiles; }},
				{QStringLiteral("Qt reads"), [&] { return !first.isEmpty() && qtReads(first); }},
				{QStringLiteral("Qt writes"), [&] { return qtWrites(folder); }},
				{QStringLiteral("TagLib reads"), [&] { return !first.isEmpty() && tagLibReads(QDir::toNativeSeparators(first)); }},
				{QStringLiteral("TagLib saves"), [&] { return !first.isEmpty() && tagLibSaves(QDir::toNativeSeparators(first)); }},
				{QStringLiteral("FFmpeg plays"), [&] { return !first.isEmpty() && ffmpegLoads(first); }},
				{QStringLiteral("Win32 lists files"), [&] { return win32FileCount(folder) == kExpectedMusicFiles; }},
				{QStringLiteral("QFile on a Win32 handle reads"), [&] { return win32HandleReads(first); }},
				{QStringLiteral("FFmpeg plays that QFile"), [&] { return ffmpegLoadsDevice(first); }},
			};
			QStringList passed;
			QStringList failed;
			for (const auto &[name, check] : checks)
				(check() ? passed : failed).append(name);
			if (!extended && !failed.isEmpty())
				failures += int(failed.size());
			print(QStringLiteral("%1, %2 form: %3%4").arg(testCase.name, extended ? QStringLiteral("\\\\?\\") : QStringLiteral("Qt"),
				failed.isEmpty() ? QStringLiteral("all pass") : QStringLiteral("FAIL ") + failed.join(QStringLiteral(", ")),
				failed.isEmpty() || passed.isEmpty() ? QString() : QStringLiteral(" (pass: %1)").arg(passed.join(QStringLiteral(", ")))));
		}
	}
	print(QStringLiteral("%1 failures in Qt's own path form").arg(failures));
	return failures > 0;
}

int showInExplorer(const QList<Case> &cases)
{
	const QString fileName = QFileInfo(musicFiles(cases.value(0).folder).value(0)).fileName();
	CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
	for (const Case &testCase : cases) {
		for (const bool extended : {false, true}) {
			const QString file = (extended ? kExtendedPrefix : QString()) + testCase.folder + QStringLiteral("\\") + fileName;
			PIDLIST_ABSOLUTE item = ILCreateFromPathW(reinterpret_cast<LPCWSTR>(file.utf16()));
			const HRESULT result = item ? SHOpenFolderAndSelectItems(item, 0, nullptr, 0) : E_FAIL;
			if (item)
				ILFree(item);
			print(QStringLiteral("%1, %2: %3").arg(testCase.name, extended ? QStringLiteral("\\\\?\\ form") : QStringLiteral("plain form"),
				!item ? QStringLiteral("ILCreateFromPathW failed") : SUCCEEDED(result) ? QStringLiteral("opened")
				: QStringLiteral("SHOpenFolderAndSelectItems 0x%1").arg(quint32(result), 8, 16, QLatin1Char('0'))));
		}
	}
	CoUninitialize();
	return 0;
}

}

int main(int argc, char *argv[])
{
	QCoreApplication app(argc, argv);
	const QStringList arguments = app.arguments().mid(1);
	if (arguments.size() == 2 && arguments[0] == QStringLiteral("explorer"))
		return showInExplorer(readManifest(arguments[1]));
	if (arguments.size() == 1)
		return runChecks(readManifest(arguments[0]));
	print(QStringLiteral("usage: paths_test <folder> | paths_test explorer <folder>"));
	return 2;
}
