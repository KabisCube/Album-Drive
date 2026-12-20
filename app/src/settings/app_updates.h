// app_updates: checks GitHub for a newer Album Drive release and installs it (Windows and Linux). The release's zip
// is downloaded into the app's folder and unpacked over it, keeping settings.ini and themes: each new file is written
// beside its target, then the target is renamed aside (a running program and its loaded libraries cannot be
// overwritten) and the new file put in its place; the files renamed aside are deleted at the next start.
// Releases older than kVersionFloor are the Python app's, which shares the asset names, and are never offered.
#pragma once

#include <QObject>
#include <QString>
#include <QStringList>
#include <QVariant>

class QNetworkAccessManager;
class QNetworkReply;
class QTemporaryFile;

class AppUpdates : public QObject
{
	Q_OBJECT
	// This build replaces its own files (a release build with ALBUM_DRIVE_SELF_UPDATE); otherwise an update is only
	// reported (can_install_updates).
	Q_PROPERTY(bool canInstall READ canInstall CONSTANT)
	Q_PROPERTY(QString version READ version CONSTANT)
	// The folder an update unpacks over: the program's own.
	Q_PROPERTY(QString installFolder READ installFolder CONSTANT)

public:
	explicit AppUpdates(QObject *parent = nullptr);

	bool canInstall() const;
	QString version() const;
	QString installFolder() const;
	// For the development checks: where the release list is read from instead of GitHub's.
	void setReleasesUrl(const QString &url) { m_releasesUrl = url; }

	// The asset this platform installs (asset_name).
	static QString assetName();
	// newest_release: the newest release at or above kVersionFloor with this platform's asset, as {version, url,
	// newer}, or null when there is none. releases is GitHub's JSON list.
	static QVariant newestRelease(const QByteArray &releases, const QString &currentVersion);
	// install_archive, unpacking a zip over root: empty when done, else what went wrong (nothing is replaced then).
	static QString installArchive(const QString &archive, const QString &root);
	// The program file the archive must hold (runnable on Linux): the running app's, unless a check names another.
	static void setProgramName(const QString &name) { s_programName = name; }
	// remove_replaced_files: the files an update renamed aside, left over from the run before it.
	static void removeReplacedFiles(const QString &root);

	// check: found with newestRelease's result, or failed.
	Q_INVOKABLE void check();
	// install: progress while downloading, then installed (restart to finish), or failed.
	Q_INVOKABLE void install(const QVariantMap &release);

	static constexpr const char *kVersionFloor = "0.3.0";

signals:
	void found(const QVariant &release);
	void failed(const QString &message);
	void progress(int percent);
	void installed();

private:
	void downloaded();
	QNetworkAccessManager *m_network = nullptr;
	QNetworkReply *m_reply = nullptr;
	QTemporaryFile *m_archive = nullptr;
	QString m_releasesUrl;
	int m_shownPercent = -1;
	static inline QString s_programName;
};
