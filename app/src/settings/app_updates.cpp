#include "app_updates.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QPointer>
#include <QRegularExpression>
#include <QSysInfo>
#include <QTemporaryFile>
#include <QStandardPaths>
#include <QThread>

#ifdef Q_OS_ANDROID
#include <QJniEnvironment>
#include <QJniObject>
#endif

#ifndef Q_OS_ANDROID
#include <mz.h>
#include <mz_strm.h>
#include <mz_zip.h>
#include <mz_zip_rw.h>
#endif

#include <algorithm>

namespace {

const QString kReleasesUrl = QStringLiteral("https://api.github.com/repos/KabisCube/Album-Drive/releases?per_page=20");
const QByteArray kUserAgent = QByteArrayLiteral("Album-Drive-updater");
constexpr int kRequestTimeoutMs = 30000;
// What an update leaves as it is in the app's folder (KEPT_ON_UPDATE).
const QStringList kKeptOnUpdate = {QStringLiteral("settings.ini"), QStringLiteral("themes")};
const QString kFreshSuffix = QStringLiteral(".update");
const QString kReplacedSuffix = QStringLiteral(".replaced");
const QString kReplacedList = QStringLiteral(".replaced-files");
const QString kDownloadTemplate = QStringLiteral(".update-download-XXXXXX.zip");
constexpr int kFullPercent = 100;

// version_numbers: every run of digits in the text.
QList<int> versionNumbers(const QString &text)
{
	QList<int> numbers;
	static const QRegularExpression digits(QStringLiteral("\\d+"));
	for (auto match = digits.globalMatch(text); match.hasNext();)
		numbers.append(match.next().captured().toInt());
	return numbers;
}

QByteArray nativePath(const QString &path)
{
#ifdef Q_OS_WIN
	return QDir::toNativeSeparators(path).toUtf8();   // minizip-ng takes UTF-8 on Windows
#else
	return QFile::encodeName(path);
#endif
}

struct FreshFile {
	QString fresh;
	QString target;
};

}

AppUpdates::AppUpdates(QObject *parent)
	: QObject(parent)
	, m_releasesUrl(kReleasesUrl)
{
}

bool AppUpdates::canInstall() const
{
	// can_install_updates: Android's installer installs any build's update (it refuses one signed with another key).
#if defined(ALBUM_DRIVE_SELF_UPDATE) || defined(Q_OS_ANDROID)
	return true;
#else
	return false;
#endif
}

QString AppUpdates::version() const
{
	return QCoreApplication::applicationVersion();
}

QString AppUpdates::installFolder() const
{
	return QCoreApplication::applicationDirPath();
}

QString AppUpdates::assetName()
{
#ifdef Q_OS_ANDROID
	return QStringLiteral("AlbumDrive-android-arm64.apk");
#else
#ifdef Q_OS_WIN
	const QString system = QStringLiteral("windows");
#else
	const QString system = QStringLiteral("linux");
#endif
	QString architecture = QSysInfo::currentCpuArchitecture().toLower();
	if (architecture == QLatin1String("amd64"))
		architecture = QStringLiteral("x86_64");
	else if (architecture == QLatin1String("aarch64"))
		architecture = QStringLiteral("arm64");
	// Zip archives on every desktop platform (the rewrite's decision; Python's Linux release is a .tar.gz).
	return QStringLiteral("AlbumDrive-%1-%2.zip").arg(system, architecture);
#endif
}

QVariant AppUpdates::newestRelease(const QByteArray &releases, const QString &currentVersion)
{
	const QJsonDocument document = QJsonDocument::fromJson(releases);
	const QString name = assetName();
	const QList<int> floor = versionNumbers(QLatin1String(kVersionFloor));
	QList<int> newest;
	QString newestUrl;
	bool any = false;
	for (const QJsonValue &value : document.array()) {
		const QJsonObject release = value.toObject();
		if (release.value(QStringLiteral("draft")).toBool())
			continue;
		const QList<int> version = versionNumbers(release.value(QStringLiteral("tag_name")).toString());
		if (version < floor)
			continue;
		for (const QJsonValue &assetValue : release.value(QStringLiteral("assets")).toArray()) {
			const QJsonObject asset = assetValue.toObject();
			if (asset.value(QStringLiteral("name")).toString() != name)
				continue;
			const QString url = asset.value(QStringLiteral("browser_download_url")).toString();
			// max() of (version, url) pairs.
			if (!any || version > newest || (version == newest && url > newestUrl)) {
				newest = version;
				newestUrl = url;
				any = true;
			}
			break;
		}
	}
	if (!any)
		return QVariant::fromValue(nullptr);
	QStringList parts;
	for (int number : newest)
		parts.append(QString::number(number));
	return QVariantMap{{QStringLiteral("version"), parts.join(QLatin1Char('.'))}, {QStringLiteral("url"), newestUrl},
		{QStringLiteral("newer"), newest > versionNumbers(currentVersion)}};
}

QString AppUpdates::installArchive(const QString &archive, const QString &root)
{
#ifdef Q_OS_ANDROID
	// install_on_android: the APK goes to Android's installer (android/src/org/albumdrive/AppUpdates.java), which then
	// asks to install it.
	Q_UNUSED(root);
	const QJniObject problem = QJniObject::callStaticObjectMethod("org/albumdrive/AppUpdates", "install",
		"(Ljava/lang/String;)Ljava/lang/String;", QJniObject::fromString(archive).object<jstring>());
	QJniEnvironment environment;
	if (environment.checkAndClearExceptions())
		return QStringLiteral("The installer could not be reached.");
	return problem.isValid() ? problem.toString() : QStringLiteral("The installer could not be reached.");
#else
	const QDir rootFolder(root);
	const QString rootInside = QDir::cleanPath(rootFolder.absolutePath()) + QLatin1Char('/');
	const QString program = !s_programName.isEmpty() ? s_programName
		: QFileInfo(QCoreApplication::applicationFilePath()).fileName();
	QList<FreshFile> unpacked;
	QString problem;
	bool programExecutable = false;
	bool programFound = false;
	void *reader = mz_zip_reader_create();
	if (reader == nullptr || mz_zip_reader_open_file(reader, nativePath(archive).constData()) != MZ_OK)
		problem = QStringLiteral("The update could not be opened.");
	int32_t status = problem.isEmpty() ? mz_zip_reader_goto_first_entry(reader) : MZ_END_OF_LIST;
	for (; problem.isEmpty() && status == MZ_OK; status = mz_zip_reader_goto_next_entry(reader)) {
		mz_zip_file *entry = nullptr;
		if (mz_zip_reader_entry_get_info(reader, &entry) != MZ_OK || entry == nullptr) {
			problem = QStringLiteral("The update could not be read.");
			break;
		}
		if (mz_zip_reader_entry_is_dir(reader) == MZ_OK)
			continue;
		// The app ships no links; one could point outside the folder, so an update holding one is refused whole.
		if (mz_zip_attrib_is_symlink(entry->external_fa, entry->version_madeby) == MZ_OK) {
			problem = QStringLiteral("The update holds a link (%1).").arg(QString::fromUtf8(entry->filename));
			break;
		}
		// The archive's top folder is dropped; what the update keeps, and anything reaching outside, is skipped.
		// Both slashes split, since Windows reads a backslash as a folder break.
		static const QRegularExpression folderBreak(QStringLiteral("[/\\\\]"));
		QStringList parts = QString::fromUtf8(entry->filename).split(folderBreak, Qt::SkipEmptyParts);
		if (parts.size() < 2)
			continue;
		parts.removeFirst();
		if (kKeptOnUpdate.contains(parts.first()) || parts.contains(QStringLiteral("..")))
			continue;
		const QString relative = parts.join(QLatin1Char('/'));
#ifdef Q_OS_WIN
		// Windows reads a colon as a drive (C:...) or a hidden stream (name:stream).
		if (relative.contains(QLatin1Char(':')))
			continue;
#endif
		const QString target = QDir::cleanPath(rootFolder.absoluteFilePath(relative));
		// Anything else that would land outside the folder is skipped too.
		if (!target.startsWith(rootInside))
			continue;
		const QString fresh = target + kFreshSuffix;
		QDir().mkpath(QFileInfo(target).absolutePath());
		QFile::remove(fresh);
		if (mz_zip_reader_entry_save_file(reader, nativePath(fresh).constData()) != MZ_OK) {
			problem = QStringLiteral("%1 could not be unpacked.").arg(relative);
			break;
		}
		// os.chmod(fresh, mode): minizip-ng gives the file the mode a zip made on Unix stored (measured,
		// qt-update-test).
		unpacked.append({fresh, target});
		if (relative == program) {
			programFound = true;
			programExecutable = QFileInfo(fresh).isExecutable();
		}
	}
	if (problem.isEmpty() && status != MZ_END_OF_LIST)
		problem = QStringLiteral("The update could not be read.");
	if (reader != nullptr) {
		mz_zip_reader_close(reader);
		mz_zip_reader_delete(&reader);
	}
#ifndef Q_OS_WIN
	// A zip not made on Unix gives the program no executable bit, and the app could not start again; then nothing is
	// replaced (the rewrite's check; Python's .tar.gz kept the modes).
	if (problem.isEmpty() && (!programFound || !programExecutable))
		problem = QStringLiteral("The update has no program that can run here.");
#else
	if (problem.isEmpty() && !programFound)
		problem = QStringLiteral("The update has no program.");
	Q_UNUSED(programExecutable);
#endif
	if (problem.isEmpty() && unpacked.isEmpty())
		problem = QStringLiteral("The update is empty.");
	if (!problem.isEmpty()) {
		for (const FreshFile &file : std::as_const(unpacked))
			QFile::remove(file.fresh);
		return problem;
	}
	QStringList replaced;
	for (const FreshFile &file : std::as_const(unpacked)) {
		if (QFile::exists(file.target)) {
			const QString aside = file.target + kReplacedSuffix;
			QFile::remove(aside);
			if (!QFile::rename(file.target, aside))
				return QStringLiteral("%1 could not be replaced.").arg(rootFolder.relativeFilePath(file.target));
			replaced.append(aside);
		}
		if (!QFile::rename(file.fresh, file.target))
			return QStringLiteral("%1 could not be put in place.").arg(rootFolder.relativeFilePath(file.target));
	}
	QFile listing(rootFolder.filePath(kReplacedList));
	if (listing.open(QIODevice::Append | QIODevice::Text))
		for (const QString &path : std::as_const(replaced))
			listing.write((path + QLatin1Char('\n')).toUtf8());
	return QString();
#endif
}

void AppUpdates::removeReplacedFiles(const QString &root)
{
	QFile listing(QDir(root).filePath(kReplacedList));
	if (!listing.open(QIODevice::ReadOnly | QIODevice::Text))
		return;
	const QStringList paths = QString::fromUtf8(listing.readAll()).split(QLatin1Char('\n'), Qt::SkipEmptyParts);
	listing.close();
	QStringList remaining;
	for (const QString &path : paths)
		if (QFile::exists(path) && !QFile::remove(path))
			remaining.append(path);
	if (remaining.isEmpty()) {
		listing.remove();
		return;
	}
	if (listing.open(QIODevice::WriteOnly | QIODevice::Truncate | QIODevice::Text))
		listing.write((remaining.join(QLatin1Char('\n')) + QLatin1Char('\n')).toUtf8());
}

namespace {

QNetworkRequest updateRequest(const QUrl &url)
{
	QNetworkRequest request(url);
	request.setHeader(QNetworkRequest::UserAgentHeader, kUserAgent);
	request.setTransferTimeout(kRequestTimeoutMs);
	return request;
}

QString replyProblem(QNetworkReply *reply)
{
	const QString text = reply->errorString();
	return text.isEmpty() ? QStringLiteral("The download failed.") : text;
}

}

void AppUpdates::check()
{
	if (m_network == nullptr)
		m_network = new QNetworkAccessManager(this);
	QNetworkReply *reply = m_network->get(updateRequest(QUrl(m_releasesUrl)));
	connect(reply, &QNetworkReply::finished, this, [this, reply] {
		reply->deleteLater();
		if (reply->error() != QNetworkReply::NoError) {
			emit failed(replyProblem(reply));
			return;
		}
		QJsonParseError parseError;
		const QByteArray body = reply->readAll();
		const QJsonDocument document = QJsonDocument::fromJson(body, &parseError);
		if (parseError.error != QJsonParseError::NoError || !document.isArray()) {
			emit failed(QStringLiteral("GitHub's answer could not be read."));
			return;
		}
		emit found(newestRelease(body, version()));
	});
}

void AppUpdates::install(const QVariantMap &release)
{
	if (m_reply != nullptr)
		return;
	if (m_network == nullptr)
		m_network = new QNetworkAccessManager(this);
	// The download goes into the app's folder (which an update writes to anyway), not the system's temporary folder;
	// on Android, whose app folder is read only, into the app's cache.
	delete m_archive;
#ifdef Q_OS_ANDROID
	const QString downloadFolder = QStandardPaths::writableLocation(QStandardPaths::CacheLocation);
	QDir().mkpath(downloadFolder);
#else
	const QString downloadFolder = installFolder();
#endif
	m_archive = new QTemporaryFile(QDir(downloadFolder).filePath(kDownloadTemplate), this);
	if (!m_archive->open()) {
		emit failed(m_archive->errorString());
		return;
	}
	m_shownPercent = -1;
	m_reply = m_network->get(updateRequest(QUrl(release.value(QStringLiteral("url")).toString())));
	connect(m_reply, &QNetworkReply::readyRead, this, [this] { m_archive->write(m_reply->readAll()); });
	connect(m_reply, &QNetworkReply::downloadProgress, this, [this](qint64 done, qint64 size) {
		if (size <= 0)
			return;
		const int percent = int(done * kFullPercent / size);
		if (percent != m_shownPercent) {
			m_shownPercent = percent;
			emit progress(percent);
		}
	});
	connect(m_reply, &QNetworkReply::finished, this, &AppUpdates::downloaded);
}

void AppUpdates::downloaded()
{
	QNetworkReply *reply = m_reply;
	m_reply = nullptr;
	reply->deleteLater();
	if (reply->error() != QNetworkReply::NoError) {
		emit failed(replyProblem(reply));
		delete m_archive;
		m_archive = nullptr;
		return;
	}
	m_archive->write(reply->readAll());
	m_archive->flush();
	const QString archive = m_archive->fileName();
	const QString root = installFolder();
	// Unpacking takes a while: off the interface's thread.
	QPointer<AppUpdates> self(this);
	QThread *worker = QThread::create([self, archive, root] {
		const QString problem = installArchive(archive, root);
		QMetaObject::invokeMethod(qApp, [self, problem] {
			if (self.isNull())
				return;
			delete self->m_archive;
			self->m_archive = nullptr;
			if (problem.isEmpty())
				emit self->installed();
			else
				emit self->failed(problem);
		});
	});
	connect(worker, &QThread::finished, worker, &QObject::deleteLater);
	worker->start();
}
