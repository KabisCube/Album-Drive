// Checks the Windows part of the app's self-update (src/app_updates.py): files of a running program, its .exe and
// the Qt DLLs it has loaded, are replaced by moving each aside as .old and putting the new one in its place; the
// new version is started and deletes the .old files once the old one has quit.
// Usage: update_test apply <folder with the new version>   run from the installed folder; replaces, restarts, quits
//        update_test finish                                 run by the new version; cleans up, writes update-log.txt
//        update_test version
// Both steps append to update-log.txt next to the program.

#include <QCoreApplication>
#include <QDir>
#include <QDirIterator>
#include <QElapsedTimer>
#include <QFile>
#include <QGuiApplication>
#include <QImage>
#include <QProcess>
#include <QThread>

#include <cstdio>

namespace {

const QString kOldSuffix = QStringLiteral(".old");
const QString kNewSuffix = QStringLiteral(".new");
const QString kLogName = QStringLiteral("update-log.txt");
constexpr int kCleanupTimeoutMs = 10000;
constexpr int kRetryMs = 100;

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

int apply(const QString &newVersionFolder)
{
	const QDir install(installFolder());
	const QString runningProgram = QCoreApplication::applicationFilePath();
	QFile overwrite(runningProgram);
	logCheck(QStringLiteral("the running .exe cannot be opened for writing (so it must be moved aside)"),
		!overwrite.open(QIODevice::ReadWrite), overwrite.errorString());
	logCheck(QStringLiteral("the running .exe cannot be deleted"), !QFile::exists(runningProgram) || !QFile(runningProgram).remove() );
	const QString loadedLibrary = install.filePath(QStringLiteral("Qt6Core.dll"));
	QFile library(loadedLibrary);
	logCheck(QStringLiteral("loaded Qt6Core.dll cannot be opened for writing"), !library.open(QIODevice::ReadWrite), library.errorString());

	const QStringList files = relativeFiles(newVersionFolder);
	int replaced = 0;
	int failed = 0;
	QStringList failures;
	for (const QString &relative : files) {
		const QString target = install.filePath(relative);
		const QString fresh = target + kNewSuffix;
		QDir().mkpath(QFileInfo(target).absolutePath());
		QFile::remove(fresh);
		if (!QFile::copy(QDir(newVersionFolder).filePath(relative), fresh)) {
			++failed;
			failures.append(relative + QStringLiteral(" (copy)"));
			continue;
		}
		if (QFile::exists(target)) {
			const QString aside = target + kOldSuffix;
			QFile::remove(aside);
			if (!QFile::rename(target, aside)) {
				++failed;
				failures.append(relative + QStringLiteral(" (move aside)"));
				QFile::remove(fresh);
				continue;
			}
		}
		if (!QFile::rename(fresh, target)) {
			++failed;
			failures.append(relative + QStringLiteral(" (put in place)"));
			continue;
		}
		++replaced;
	}
	logCheck(QStringLiteral("every file replaced while running, the .exe and loaded DLLs included"), failed == 0,
		QStringLiteral("%1 replaced, %2 failed %3").arg(replaced).arg(failed).arg(failures.join(QStringLiteral(", "))));
	const bool started = QProcess::startDetached(runningProgram, {QStringLiteral("finish")}, installFolder());
	logCheck(QStringLiteral("the new version started"), started);
	return failed == 0 && started ? 0 : 1;
}

int finish()
{
	QImage probe(1, 1, QImage::Format_RGB32);
	logCheck(QStringLiteral("the new version runs with the new Qt DLLs"), !probe.isNull(), QStringLiteral("Qt %1").arg(QString::fromLatin1(qVersion())));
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
	logCheck(QStringLiteral("the .old files deleted after the old version quit"), leftovers.isEmpty(),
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
		return apply(arguments[1]);
	if (command == QStringLiteral("finish"))
		return finish();
	if (command == QStringLiteral("version")) {
		std::printf("%d\n", TEST_VERSION);
		return 0;
	}
	std::printf("usage: update_test apply <new version folder> | finish | version\n");
	return 2;
}
