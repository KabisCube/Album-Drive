// Checks the Windows and Linux part of the app's self-update (src/app_updates.py): files of a running program, its
// executable and the Qt libraries it has loaded, are replaced by moving each aside as .old and putting the new one in
// its place; the new version is started and deletes the .old files once the old one has quit.
// The new version comes as a folder or as a zip archive, unpacked with minizip-ng. In a zip, the first folder level
// is dropped, as in the app's release archives; Unix file modes are restored by minizip-ng when the archive says it
// was made on Unix.
// Usage: update_test apply <folder or .zip with the new version>   run from the installed folder; replaces, restarts
//        update_test finish                                        run by the new version; cleans up
//        update_test version
// Both steps append to update-log.txt next to the program.
// On Linux, the installed folder holds the Qt libraries in lib/ (make_linux_versions.sh), so they are replaced too.

#include <QCoreApplication>
#include <QDir>
#include <QDirIterator>
#include <QElapsedTimer>
#include <QFile>
#include <QGuiApplication>
#include <QImage>
#include <QProcess>
#include <QThread>

#include <mz.h>
#include <mz_strm.h>
#include <mz_zip.h>
#include <mz_zip_rw.h>

#include <cstdio>

#ifdef Q_OS_LINUX
#include <sys/stat.h>
#endif

namespace {

const QString kOldSuffix = QStringLiteral(".old");
const QString kNewSuffix = QStringLiteral(".new");
const QString kLogName = QStringLiteral("update-log.txt");
const QString kZipSuffix = QStringLiteral(".zip");
constexpr int kCleanupTimeoutMs = 10000;
constexpr int kRetryMs = 100;
constexpr int kOctalBase = 8;
#ifdef Q_OS_LINUX
constexpr mode_t kPermissionBits = 07777;   // permission, setuid, setgid and sticky bits of st_mode
#endif

#ifdef Q_OS_WIN
const QString kLoadedQtCore = QStringLiteral("Qt6Core.dll");
#else
const QString kLoadedQtCore = QStringLiteral("lib/libQt6Core.so.6");
#endif

QString installFolder()
{
	return QCoreApplication::applicationDirPath();
}

void log(const QString &text)
{
	QFile file(QDir(installFolder()).filePath(kLogName));
	if (file.open(QIODevice::Append | QIODevice::Text))
		file.write(QStringLiteral("v%1: %2\n").arg(TEST_VERSION).arg(text).toUtf8());
}

void logCheck(const QString &name, bool passed, const QString &detail = QString())
{
	log(QStringLiteral("%1 %2%3").arg(passed ? QStringLiteral("PASS") : QStringLiteral("FAIL"), name,
		detail.isEmpty() ? QString() : QStringLiteral(": ") + detail));
}

QStringList relativeFiles(const QString &folder)
{
	QStringList files;
	QDirIterator iterator(folder, QDir::Files, QDirIterator::Subdirectories);
	while (iterator.hasNext())
		files.append(QDir(folder).relativeFilePath(iterator.next()));
	return files;
}

// The file's Unix permission bits in octal, or "-" where there are none.
QString unixMode(const QString &path)
{
#ifdef Q_OS_LINUX
	struct stat status {};
	if (stat(QFile::encodeName(path).constData(), &status) == 0)
		return QString::number(status.st_mode & kPermissionBits, kOctalBase);
#else
	Q_UNUSED(path);
#endif
	return QStringLiteral("-");
}

QByteArray nativePath(const QString &path)
{
#ifdef Q_OS_WIN
	return QDir::toNativeSeparators(path).toUtf8();   // minizip-ng takes UTF-8 on Windows
#else
	return QFile::encodeName(path);
#endif
}

// A new file ready beside its target: target.new, from a folder or from a zip entry.
struct FreshFile {
	QString relative;
	QString fresh;
};

bool copyFromFolder(const QString &folder, QList<FreshFile> &fresh, QStringList &failures)
{
	for (const QString &relative : relativeFiles(folder)) {
		const QString source = QDir(folder).filePath(relative);
		const QString target = QDir(installFolder()).filePath(relative);
		const QString freshPath = target + kNewSuffix;
		QDir().mkpath(QFileInfo(target).absolutePath());
		QFile::remove(freshPath);
		if (!QFile::copy(source, freshPath) || !QFile::setPermissions(freshPath, QFile::permissions(source))) {
			failures.append(relative + QStringLiteral(" (copy)"));
			continue;
		}
		fresh.append({relative, freshPath});
	}
	return failures.isEmpty();
}

bool unpackZip(const QString &archive, QList<FreshFile> &fresh, QStringList &failures)
{
	void *reader = mz_zip_reader_create();
	if (!reader || mz_zip_reader_open_file(reader, nativePath(archive).constData()) != MZ_OK) {
		failures.append(archive + QStringLiteral(" (open)"));
		mz_zip_reader_delete(&reader);
		return false;
	}
	int32_t status = mz_zip_reader_goto_first_entry(reader);
	for (; status == MZ_OK; status = mz_zip_reader_goto_next_entry(reader)) {
		mz_zip_file *entry = nullptr;
		if (mz_zip_reader_entry_get_info(reader, &entry) != MZ_OK || !entry) {
			failures.append(QStringLiteral("(entry info)"));
			continue;
		}
		if (mz_zip_reader_entry_is_dir(reader) == MZ_OK)
			continue;
		QStringList parts = QString::fromUtf8(entry->filename).split(QLatin1Char('/'), Qt::SkipEmptyParts);
		if (parts.size() < 2 || parts.contains(QStringLiteral("..")))
			continue;
		parts.removeFirst();
		const QString relative = parts.join(QLatin1Char('/'));
		const QString target = QDir(installFolder()).filePath(relative);
		const QString freshPath = target + kNewSuffix;
		QDir().mkpath(QFileInfo(target).absolutePath());
		QFile::remove(freshPath);
		if (mz_zip_reader_entry_save_file(reader, nativePath(freshPath).constData()) != MZ_OK) {
			failures.append(relative + QStringLiteral(" (unpack)"));
			continue;
		}
		log(QStringLiteral("unpacked %1: made by host %2, stored mode %3, mode on disk %4").arg(relative)
			.arg(MZ_HOST_SYSTEM(entry->version_madeby))
			.arg(QString::number(entry->external_fa >> 16, kOctalBase)).arg(unixMode(freshPath)));
		fresh.append({relative, freshPath});
	}
	if (status != MZ_END_OF_LIST)
		failures.append(QStringLiteral("(reading entries: %1)").arg(status));
	mz_zip_reader_close(reader);
	mz_zip_reader_delete(&reader);
	return failures.isEmpty();
}

// On Linux: the path the running process mapped a library from, as /proc/self/maps lists it.
QString mappedPath(const QString &libraryName)
{
	QFile maps(QStringLiteral("/proc/self/maps"));
	if (!maps.open(QIODevice::ReadOnly | QIODevice::Text))
		return QString();
	const QStringList lines = QString::fromUtf8(maps.readAll()).split(QLatin1Char('\n'));
	for (const QString &line : lines) {
		const qsizetype slash = line.indexOf(QLatin1Char('/'));
		if (slash >= 0 && line.contains(libraryName))
			return line.mid(slash);
	}
	return QString();
}

int apply(const QString &newVersion)
{
	const QDir install(installFolder());
	const QString runningProgram = QCoreApplication::applicationFilePath();
	QFile overwrite(runningProgram);
	logCheck(QStringLiteral("the running program cannot be opened for writing (so it must be moved aside)"),
		!overwrite.open(QIODevice::ReadWrite), overwrite.errorString());
	overwrite.close();
	const QString loadedLibrary = install.filePath(kLoadedQtCore);
#ifdef Q_OS_WIN
	logCheck(QStringLiteral("the running .exe cannot be deleted"), !QFile(runningProgram).remove());
	QFile library(loadedLibrary);
	logCheck(QStringLiteral("loaded Qt6Core.dll cannot be opened for writing"), !library.open(QIODevice::ReadWrite), library.errorString());
#else
	logCheck(QStringLiteral("Qt Core is loaded from the installed folder"), mappedPath(QStringLiteral("libQt6Core.so")) == loadedLibrary,
		mappedPath(QStringLiteral("libQt6Core.so")));
	QFile library(loadedLibrary);
	const bool libraryWritable = library.open(QIODevice::ReadWrite);
	library.close();
	log(QStringLiteral("note: the loaded Qt Core library %1 be opened for writing%2").arg(
		libraryWritable ? QStringLiteral("can") : QStringLiteral("cannot"),
		libraryWritable ? QStringLiteral(" (writing in place would change the running program's code, so it is moved aside too)") : QString()));
#endif

	QList<FreshFile> fresh;
	QStringList failures;
	const bool fromZip = newVersion.endsWith(kZipSuffix, Qt::CaseInsensitive);
	log(QStringLiteral("new version from %1 %2").arg(fromZip ? QStringLiteral("zip") : QStringLiteral("folder"), newVersion));
	const bool prepared = fromZip ? unpackZip(newVersion, fresh, failures) : copyFromFolder(newVersion, fresh, failures);
	logCheck(QStringLiteral("every new file unpacked beside its target"), prepared && !fresh.isEmpty(),
		QStringLiteral("%1 files%2").arg(fresh.size()).arg(failures.isEmpty() ? QString() : QStringLiteral(", failed: ") + failures.join(QStringLiteral(", "))));
	if (!prepared || fresh.isEmpty()) {
		for (const FreshFile &file : fresh)
			QFile::remove(file.fresh);
		return 1;
	}

	int replaced = 0;
	QStringList replaceFailures;
	for (const FreshFile &file : fresh) {
		const QString target = install.filePath(file.relative);
		if (QFile::exists(target)) {
			const QString aside = target + kOldSuffix;
			QFile::remove(aside);
			if (!QFile::rename(target, aside)) {
				replaceFailures.append(file.relative + QStringLiteral(" (move aside)"));
				QFile::remove(file.fresh);
				continue;
			}
		}
		if (!QFile::rename(file.fresh, target)) {
			replaceFailures.append(file.relative + QStringLiteral(" (put in place)"));
			continue;
		}
		++replaced;
	}
	logCheck(QStringLiteral("every file replaced while running, the program and loaded Qt libraries included"), replaceFailures.isEmpty(),
		QStringLiteral("%1 replaced%2").arg(replaced).arg(replaceFailures.isEmpty() ? QString() : QStringLiteral(", failed: ") + replaceFailures.join(QStringLiteral(", "))));
#ifdef Q_OS_LINUX
	logCheck(QStringLiteral("the new program file is executable"), QFileInfo(runningProgram).isExecutable(),
		QStringLiteral("mode %1").arg(unixMode(runningProgram)));
#endif
	const bool started = QProcess::startDetached(runningProgram, {QStringLiteral("finish")}, installFolder());
	logCheck(QStringLiteral("the new version started"), started);
	return replaceFailures.isEmpty() && started ? 0 : 1;
}

int finish()
{
	QImage probe(1, 1, QImage::Format_RGB32);
	logCheck(QStringLiteral("the new version runs with the new Qt libraries"), !probe.isNull(), QStringLiteral("Qt %1").arg(QString::fromLatin1(qVersion())));
#ifdef Q_OS_LINUX
	const QString mapped = mappedPath(QStringLiteral("libQt6Core.so"));
	logCheck(QStringLiteral("the new version mapped the new Qt Core, not the one moved aside"),
		mapped == QDir(installFolder()).filePath(kLoadedQtCore), mapped);
#endif
	QStringList leftovers;
	QElapsedTimer timer;
	timer.start();
	int firstTryLeft = -1;
	do {
		leftovers.clear();
		for (const QString &relative : relativeFiles(installFolder())) {
			if (relative.endsWith(kOldSuffix) && !QFile::remove(QDir(installFolder()).filePath(relative)))
				leftovers.append(relative);
		}
		if (firstTryLeft < 0)
			firstTryLeft = int(leftovers.size());
		if (!leftovers.isEmpty())
			QThread::msleep(kRetryMs);
	} while (!leftovers.isEmpty() && timer.elapsed() < kCleanupTimeoutMs);
	logCheck(QStringLiteral("the .old files deleted"), leftovers.isEmpty(),
		QStringLiteral("%1 still locked on the first try, all gone after %2 ms%3").arg(firstTryLeft).arg(timer.elapsed())
		.arg(leftovers.isEmpty() ? QString() : QStringLiteral(", left: ") + leftovers.join(QStringLiteral(", "))));
	log(QStringLiteral("done"));
	return leftovers.isEmpty() ? 0 : 1;
}

}

int main(int argc, char *argv[])
{
	QGuiApplication app(argc, argv);
	const QStringList arguments = app.arguments().mid(1);
	const QString command = arguments.value(0);
	if (command == QStringLiteral("apply") && arguments.size() == 2)
		return apply(QFileInfo(arguments[1]).absoluteFilePath());
	if (command == QStringLiteral("finish"))
		return finish();
	if (command == QStringLiteral("version")) {
		std::printf("%d\n", TEST_VERSION);
		return 0;
	}
	std::printf("usage: update_test apply <new version folder or .zip> | finish | version\n");
	return 2;
}
