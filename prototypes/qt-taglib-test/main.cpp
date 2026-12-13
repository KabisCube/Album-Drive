// Checks that TagLib, from C++, reads and writes tags the way Album Drive's mutagen code does.
// compare.py drives it against the app's own metadata.py and library.py.
// Usage:
//   tag_tool read <file>                  print what the app would read (editor fields, cover, library scan) as JSON
//   tag_tool write <file> <request.json>  write like the editor: {"fields": {id: text}, "artwork": null | "" | "<image path>"}
//   tag_tool scan <folder> [rounds]       read every music file below the folder like a library scan, and time it;
//                                         with rounds, read them all that many times (timing without copying files)
//   tag_tool props <file>                 print the "All tags" view: TagLib properties of the app's tag, and unsupported items, and what a save would drop
//   tag_tool setprops <file> <request.json>  save it: {"set": {name: [values]}, "remove_unsupported": [name]}
//   tag_tool check <inputs> <work folder>  the batch run identically on the desktop and the phone (see checkCommand)
// On Android options come from the launching intent's "testOptions" extra (adb shell am start ... --es testOptions "...").
// With none, the app runs check on its built-in inputs, printing to logcat. With "scan <folder>" it reads every
// music file below the folder (read-only) and writes one JSON line per track to scan.jsonl in the app's
// external files folder (/sdcard/Android/data/<package>/files), for adb pull.

#include "tag_fields.h"

#include <QCoreApplication>
#include <QDir>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QCryptographicHash>
#include <QDirIterator>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QTextStream>

#ifdef Q_OS_ANDROID
#include <QGuiApplication>
#include <QJniObject>
#include <QTimer>
#include <QtCore/qcoreapplication_platform.h>
#endif

namespace {
constexpr int kUsageError = 2;
// library.EXTENSIONS
const QStringList kMusicExtensions = {QStringLiteral("mp3"), QStringLiteral("flac"), QStringLiteral("ogg"), QStringLiteral("opus"),
	QStringLiteral("m4a"), QStringLiteral("aac"), QStringLiteral("wav"), QStringLiteral("aif"), QStringLiteral("aiff"), QStringLiteral("wma")};

void printJson(const QJsonObject &object)
{
	QTextStream(stdout) << QJsonDocument(object).toJson(QJsonDocument::Compact) << Qt::endl;
}

QString sha1(const QByteArray &data)
{
	return QString::fromLatin1(QCryptographicHash::hash(data, QCryptographicHash::Sha1).toHex());
}

QJsonObject reportJson(const QString &path, const TagReport &report)
{
	QJsonObject fields;
	for (auto field = report.fields.cbegin(); field != report.fields.cend(); ++field)
		fields.insert(field.key(), field.value());
	return QJsonObject{
		{QStringLiteral("path"), path},
		{QStringLiteral("opened"), report.opened},
		{QStringLiteral("file_type"), report.fileType},
		{QStringLiteral("family"), familyName(report.family)},
		{QStringLiteral("fields"), fields},
		{QStringLiteral("artwork_bytes"), report.artwork.size()},
		{QStringLiteral("artwork_sha1"), report.artwork.isEmpty() ? QString() : sha1(report.artwork)},
		{QStringLiteral("library"), report.library},
		{QStringLiteral("has_id3v1"), report.hasId3v1},
		{QStringLiteral("has_riff_info"), report.hasRiffInfo},
	};
}

int writeCommand(const QString &path, const QString &requestPath)
{
	QFile requestFile(requestPath);
	if (!requestFile.open(QIODevice::ReadOnly)) {
		printJson({{QStringLiteral("error"), QStringLiteral("cannot read %1").arg(requestPath)}});
		return 1;
	}
	const QJsonObject request = QJsonDocument::fromJson(requestFile.readAll()).object();
	QMap<QString, QString> fields;
	const QJsonObject fieldObject = request.value(QStringLiteral("fields")).toObject();
	for (auto field = fieldObject.constBegin(); field != fieldObject.constEnd(); ++field)
		fields.insert(field.key(), field.value().toString());
	// artwork: absent or null keeps covers, "" removes them, a path replaces the front cover.
	QByteArray artwork;
	const QJsonValue artworkValue = request.value(QStringLiteral("artwork"));
	const bool changeArtwork = artworkValue.isString();
	if (changeArtwork && !artworkValue.toString().isEmpty()) {
		QFile image(artworkValue.toString());
		if (!image.open(QIODevice::ReadOnly)) {
			printJson({{QStringLiteral("error"), QStringLiteral("cannot read %1").arg(artworkValue.toString())}});
			return 1;
		}
		artwork = image.readAll();
	}
	QStringList dropped;
	const QString error = writeTags(path, fields, changeArtwork ? &artwork : nullptr, &dropped);
	printJson({{QStringLiteral("error"), error}, {QStringLiteral("dropped"), QJsonArray::fromStringList(dropped)}});
	return error.isEmpty() ? 0 : 1;
}

// props: the "All tags" tab's view of a file.
int propsCommand(const QString &path)
{
	const PropertyReport report = readProperties(path);
	QJsonObject properties;
	for (auto property = report.properties.cbegin(); property != report.properties.cend(); ++property)
		properties.insert(property.key(), QJsonArray::fromStringList(property.value()));
	printJson({{QStringLiteral("opened"), report.opened}, {QStringLiteral("properties"), properties},
		{QStringLiteral("unsupported"), QJsonArray::fromStringList(report.unsupported)},
		{QStringLiteral("dropped_on_save"), QJsonArray::fromStringList(report.droppedOnSave)}});
	return report.opened ? 0 : 1;
}

// setprops: the "All tags" tab's save. Request: {"set": {name: [values], ...}, "remove_unsupported": [name, ...]};
// an empty values list removes the name.
int setPropsCommand(const QString &path, const QString &requestPath)
{
	QFile requestFile(requestPath);
	if (!requestFile.open(QIODevice::ReadOnly)) {
		printJson({{QStringLiteral("error"), QStringLiteral("cannot read %1").arg(requestPath)}});
		return 1;
	}
	const QJsonObject request = QJsonDocument::fromJson(requestFile.readAll()).object();
	QMap<QString, QStringList> changes;
	const QJsonObject set = request.value(QStringLiteral("set")).toObject();
	for (auto change = set.constBegin(); change != set.constEnd(); ++change) {
		QStringList values;
		for (const QJsonValue &value : change.value().toArray())
			values.append(value.toString());
		changes.insert(change.key(), values);
	}
	QStringList removeUnsupported;
	for (const QJsonValue &value : request.value(QStringLiteral("remove_unsupported")).toArray())
		removeUnsupported.append(value.toString());
	QStringList rejected;
	QStringList dropped;
	const QString error = writeProperties(path, changes, removeUnsupported, &rejected, &dropped);
	printJson({{QStringLiteral("error"), error}, {QStringLiteral("rejected"), QJsonArray::fromStringList(rejected)},
		{QStringLiteral("dropped"), QJsonArray::fromStringList(dropped)}});
	return error.isEmpty() ? 0 : 1;
}

int scanCommand(const QString &folder, int rounds)
{
	QStringList files;
	QDirIterator iterator(folder, QDir::Files | QDir::NoDotAndDotDot, QDirIterator::Subdirectories);
	while (iterator.hasNext()) {
		const QString file = iterator.next();
		if (kMusicExtensions.contains(QFileInfo(file).suffix().toLower()))
			files.append(file);
	}
	files.sort();
	QElapsedTimer timer;
	timer.start();
	int withArt = 0;
	int unopened = 0;
	QJsonArray tracks;
	for (int round = 0; round < rounds; ++round) {
		for (const QString &file : files) {
			const TagReport report = readTags(file);
			withArt += report.artwork.isEmpty() ? 0 : 1;
			unopened += report.opened ? 0 : 1;
			if (round > 0)
				continue;
			QJsonObject track = report.library;
			track.insert(QStringLiteral("path"), file);
			track.insert(QStringLiteral("artwork_sha1"), report.artwork.isEmpty() ? QString() : sha1(report.artwork));
			tracks.append(track);
		}
	}
	printJson({{QStringLiteral("files"), files.size()}, {QStringLiteral("rounds"), rounds}, {QStringLiteral("milliseconds"), timer.elapsed()},
		{QStringLiteral("with_artwork"), withArt}, {QStringLiteral("not_opened"), unopened}, {QStringLiteral("tracks"), tracks}});
	return 0;
}
// One result line: stdout on the desktop, logcat on Android. "CHECK " marks the lines to compare.
void checkLine(const QString &line)
{
#ifdef Q_OS_ANDROID
	qInfo().noquote() << QStringLiteral("CHECK ") + line;
#else
	QTextStream(stdout) << QStringLiteral("CHECK ") << line << Qt::endl;
#endif
}

QString fileSha1(const QString &path)
{
	QFile file(path);
	return file.open(QIODevice::ReadOnly) ? sha1(file.readAll()) : QStringLiteral("unreadable");
}

// The same batch on every platform, so the outputs can be compared line by line:
//  - READ: what TagLib reads from every input file (editor fields, cover, library values);
//  - WRITE: each untouched format file (format-<x>.<ext>) copied and written with request.json's fields and
//    cover; the SHA-1 of the written bytes, the error if any, and what TagLib then reads back.
// request.json: {"fields": {...}, "artwork": "<image file name in the inputs folder>"}.
int checkCommand(const QDir &inputs, const QDir &work)
{
	work.mkpath(QStringLiteral("."));
	QFile requestFile(inputs.filePath(QStringLiteral("request.json")));
	if (!requestFile.open(QIODevice::ReadOnly)) {
		checkLine(QStringLiteral("FAIL no request.json in %1").arg(inputs.path()));
		return 1;
	}
	const QJsonObject request = QJsonDocument::fromJson(requestFile.readAll()).object();
	QMap<QString, QString> fields;
	const QJsonObject fieldObject = request.value(QStringLiteral("fields")).toObject();
	for (auto field = fieldObject.constBegin(); field != fieldObject.constEnd(); ++field)
		fields.insert(field.key(), field.value().toString());
	QFile coverFile(inputs.filePath(request.value(QStringLiteral("artwork")).toString()));
	if (!coverFile.open(QIODevice::ReadOnly)) {
		checkLine(QStringLiteral("FAIL cover image missing"));
		return 1;
	}
	const QByteArray cover = coverFile.readAll();
	static const QRegularExpression untouchedFormatFile(QStringLiteral("^format-[a-z0-9]+\\.[a-z0-9]+$"));
	const auto withoutPath = [](QJsonObject report) { report.remove(QStringLiteral("path")); return report; };
	const auto compact = [](const QJsonObject &object) { return QString::fromUtf8(QJsonDocument(object).toJson(QJsonDocument::Compact)); };
	int files = 0;
	for (const QString &name : inputs.entryList(QDir::Files, QDir::Name)) {
		if (!kMusicExtensions.contains(QFileInfo(name).suffix().toLower()))
			continue;
		files += 1;
		const QString input = inputs.filePath(name);
		checkLine(QStringLiteral("READ %1 %2").arg(name, compact(withoutPath(reportJson(input, readTags(input))))));
		if (!untouchedFormatFile.match(name).hasMatch())
			continue;
		const QString written = work.filePath(QStringLiteral("written-") + name);
		QFile::remove(written);
		if (!QFile::copy(input, written) || !QFile::setPermissions(written, QFile::ReadOwner | QFile::WriteOwner)) {
			checkLine(QStringLiteral("FAIL cannot copy %1").arg(name));
			continue;
		}
		const QString error = writeTags(written, fields, &cover);
		checkLine(QStringLiteral("WRITE %1 sha1 %2 error %3").arg(name, fileSha1(written), error.isEmpty() ? QStringLiteral("none") : error));
		checkLine(QStringLiteral("REREAD %1 %2").arg(name, compact(withoutPath(reportJson(written, readTags(written))))));
	}
	checkLine(QStringLiteral("DONE %1 files").arg(files));
	return 0;
}

// Reads every music file below the folder like the library scan and writes one JSON line per track.
int scanToFile(const QString &folder, const QString &outputPath)
{
	QStringList files;
	QDirIterator iterator(folder, QDir::Files | QDir::NoDotAndDotDot, QDirIterator::Subdirectories);
	while (iterator.hasNext()) {
		const QString file = iterator.next();
		if (kMusicExtensions.contains(QFileInfo(file).suffix().toLower()))
			files.append(file);
	}
	files.sort();
	QFile output(outputPath);
	if (!output.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
		checkLine(QStringLiteral("FAIL cannot write %1").arg(outputPath));
		return 1;
	}
	QElapsedTimer timer;
	timer.start();
	int withArt = 0;
	int unopened = 0;
	for (const QString &file : files) {
		const TagReport report = readTags(file);
		withArt += report.artwork.isEmpty() ? 0 : 1;
		unopened += report.opened ? 0 : 1;
		output.write(QJsonDocument(reportJson(file, report)).toJson(QJsonDocument::Compact) + '\n');
	}
	checkLine(QStringLiteral("SCAN DONE %1 files in %2 ms, with art %3, not opened %4").arg(files.size()).arg(timer.elapsed()).arg(withArt).arg(unopened));
	return 0;
}

#ifdef Q_OS_ANDROID
// The launching intent's "testOptions" extra, split on spaces (Qt's own argument extra is ignored by release builds).
QStringList intentOptions()
{
	const QJniObject context = QNativeInterface::QAndroidApplication::context();
	const QJniObject intent = context.callObjectMethod("getIntent", "()Landroid/content/Intent;");
	if (!intent.isValid())
		return {};
	const QJniObject extra = intent.callObjectMethod("getStringExtra", "(Ljava/lang/String;)Ljava/lang/String;",
		QJniObject::fromString(QStringLiteral("testOptions")).object<jstring>());
	return extra.isValid() ? extra.toString().split(QLatin1Char(' '), Qt::SkipEmptyParts) : QStringList{};
}

// The app's external files folder, which adb can read without root.
QString externalFilesFolder()
{
	const QJniObject context = QNativeInterface::QAndroidApplication::context();
	const QJniObject folder = context.callObjectMethod("getExternalFilesDir", "(Ljava/lang/String;)Ljava/io/File;", nullptr);
	return folder.isValid() ? folder.callObjectMethod("getAbsolutePath", "()Ljava/lang/String;").toString() : QString();
}

// TagLib reads plain files, so the built-in inputs are copied to the app's data folder first.
QDir copyBuiltInInputs()
{
	const QDir builtIn(QStringLiteral(":/inputs"));
	const QDir copies(QDir(QStandardPaths::writableLocation(QStandardPaths::AppDataLocation)).filePath(QStringLiteral("inputs")));
	copies.mkpath(QStringLiteral("."));
	for (const QString &name : builtIn.entryList(QDir::Files)) {
		const QString target = copies.filePath(name);
		QFile::remove(target);
		if (!QFile::copy(builtIn.filePath(name), target))
			checkLine(QStringLiteral("FAIL cannot copy built-in %1").arg(name));
		QFile::setPermissions(target, QFile::ReadOwner | QFile::WriteOwner);
	}
	return copies;
}
#endif
} // namespace

int main(int argc, char *argv[])
{
#ifdef Q_OS_ANDROID
	// Qt on Android needs its Java activity, so this runs as an APK: the check runs once, then the app quits.
	qInfo("tag test: main entered");
	QGuiApplication app(argc, argv);
	qInfo("tag test: application created");
	QTimer::singleShot(0, &app, [&app]() {
		qInfo("tag test: check starting");
		const QStringList options = intentOptions();
		if (options.size() == 2 && options.at(0) == QLatin1String("scan")) {
			app.exit(scanToFile(options.at(1), QDir(externalFilesFolder()).filePath(QStringLiteral("scan.jsonl"))));
			return;
		}
		const QDir inputs = copyBuiltInInputs();
		const int result = checkCommand(inputs, QDir(QDir(QStandardPaths::writableLocation(QStandardPaths::AppDataLocation)).filePath(QStringLiteral("work"))));
		app.exit(result);
	});
	return app.exec();
#else
	// QImage needs an application object to load its JPEG plugin.
	QCoreApplication app(argc, argv);
	const QStringList arguments = app.arguments();
	const QString command = arguments.value(1);
	if (command == QLatin1String("read") && arguments.size() == 3) {
		printJson(reportJson(arguments.at(2), readTags(arguments.at(2))));
		return 0;
	}
	if (command == QLatin1String("write") && arguments.size() == 4)
		return writeCommand(arguments.at(2), arguments.at(3));
	if (command == QLatin1String("props") && arguments.size() == 3)
		return propsCommand(arguments.at(2));
	if (command == QLatin1String("setprops") && arguments.size() == 4)
		return setPropsCommand(arguments.at(2), arguments.at(3));
	if (command == QLatin1String("check") && arguments.size() == 4)
		return checkCommand(QDir(arguments.at(2)), QDir(arguments.at(3)));
	if (command == QLatin1String("scan") && (arguments.size() == 3 || arguments.size() == 4)) {
		bool roundsOk = true;
		const int rounds = arguments.size() == 4 ? arguments.at(3).toInt(&roundsOk) : 1;
		if (roundsOk && rounds > 0)
			return scanCommand(arguments.at(2), rounds);
	}
	QTextStream(stderr) << "usage: tag_tool read <file> | write <file> <request.json> | props <file> | setprops <file> <request.json> | scan <folder> [rounds] | check <inputs> <work folder>" << Qt::endl;
	return kUsageError;
#endif
}
