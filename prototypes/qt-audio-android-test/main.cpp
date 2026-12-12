// Checks Qt Multimedia playback from C++ the way Album Drive needs it, on the desktop and on Android.
// Desktop usage: audio_test <tracks folder> <output folder> [option ...]
// On Android the tracks (from make_tracks.sh) are built in as resources and copied to the app's data folder;
// options come from the launching intent's "testOptions" extra (adb shell am start ... --es testOptions "...").
// Options:
//   formats     play every format file a few seconds each, report PASS/FAIL per format, then quit
//   background  start the media service and play the long track, logging progress (screen off, lock screen)
//   effects     with background: also play a QSoundEffect click every few seconds
// With no option the window offers manual play, pause, next and previous.

#include "media_session.h"
#include "test_log.h"
#include "track_player.h"

#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QQmlContext>
#include <QQuickView>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>

#ifdef Q_OS_ANDROID
#include <QJniObject>
#include <QtCore/qcoreapplication_platform.h>
#endif

namespace {
// Desktop arguments before the options: the program name, the tracks folder and the output folder.
constexpr int kFixedArguments = 3;
constexpr int kDesktopWidth = 480;
constexpr int kDesktopHeight = 320;

QStringList optionWords(const QGuiApplication &app)
{
#ifdef Q_OS_ANDROID
	Q_UNUSED(app)
	// Qt's own applicationArguments extra is read only by debuggable builds, so read our own extra.
	const QJniObject context = QNativeInterface::QAndroidApplication::context();
	const QJniObject intent = context.callObjectMethod("getIntent", "()Landroid/content/Intent;");
	if (!intent.isValid())
		return {};
	const QJniObject extra = intent.callObjectMethod("getStringExtra", "(Ljava/lang/String;)Ljava/lang/String;",
		QJniObject::fromString(QStringLiteral("testOptions")).object<jstring>());
	return extra.isValid() ? extra.toString().split(QLatin1Char(' '), Qt::SkipEmptyParts) : QStringList{};
#else
	return app.arguments().mid(kFixedArguments);
#endif
}

// The tracks as local files. On Android, resources are copied out first: the player is given plain files,
// like the music files the app plays.
QStringList trackFiles(const QDir &tracksFolder, const QDir &dataFolder, TestLog &log)
{
#ifdef Q_OS_ANDROID
	const QDir copies(dataFolder.filePath(QStringLiteral("tracks")));
	copies.mkpath(QStringLiteral("."));
	for (const QString &name : tracksFolder.entryList(QDir::Files)) {
		const QString target = copies.filePath(name);
		if (!QFile::exists(target) && !QFile::copy(tracksFolder.filePath(name), target))
			log.line(QStringLiteral("FAIL could not copy %1").arg(name));
	}
	const QDir folder = copies;
#else
	Q_UNUSED(dataFolder) Q_UNUSED(log)
	const QDir folder = tracksFolder;
#endif
	QStringList files;
	for (const QString &name : folder.entryList({QStringLiteral("format-*"), QStringLiteral("background-*")}, QDir::Files, QDir::Name))
		files.append(folder.filePath(name));
	return files;
}
} // namespace

int main(int argc, char *argv[])
{
	QGuiApplication app(argc, argv);
#ifdef Q_OS_ANDROID
	const QDir tracksFolder(QStringLiteral(":/tracks"));
	const QDir outputFolder(QStandardPaths::writableLocation(QStandardPaths::AppDataLocation));
#else
	if (argc < kFixedArguments) {
		QTextStream(stdout) << "usage: audio_test <tracks folder> <output folder> [option ...]" << Qt::endl;
		return 2;
	}
	const QDir tracksFolder(QString::fromLocal8Bit(argv[1]));
	const QDir outputFolder(QString::fromLocal8Bit(argv[2]));
#endif
	outputFolder.mkpath(QStringLiteral("."));
	TestLog log(outputFolder);
	const QStringList options = optionWords(app);
	log.line(QStringLiteral("Options: %1").arg(options.isEmpty() ? QStringLiteral("none") : options.join(QLatin1Char(' '))));

	const QStringList tracks = trackFiles(tracksFolder, outputFolder, log);
	if (tracks.isEmpty()) {
		log.line(QStringLiteral("FAIL no tracks in %1").arg(tracksFolder.path()));
		log.finish();
		return 1;
	}
#ifdef Q_OS_ANDROID
	const QString clickPath = QDir(outputFolder.filePath(QStringLiteral("tracks"))).filePath(QStringLiteral("click.wav"));
#else
	const QString clickPath = tracksFolder.filePath(QStringLiteral("click.wav"));
#endif

	MediaSession session;
	TrackPlayer player(tracks, QUrl::fromLocalFile(clickPath), &log, &session);

	QQuickView view;
	view.rootContext()->setContextProperty(QStringLiteral("player"), &player);
	view.setResizeMode(QQuickView::SizeRootObjectToView);
	view.loadFromModule(QStringLiteral("AudioTest"), QStringLiteral("Main"));
	if (view.status() != QQuickView::Ready) {
		for (const QQmlError &error : view.errors())
			log.line(QStringLiteral("FAIL QML: %1").arg(error.toString()));
		log.finish();
		return 1;
	}
#ifdef Q_OS_ANDROID
	view.showFullScreen();
	// Only where the media notification matters: the permission dialog would cover the format check.
	if (options.contains(QStringLiteral("background")))
		session.requestNotificationPermission();
#else
	view.resize(kDesktopWidth, kDesktopHeight);
	view.show();
#endif

	QObject::connect(&player, &TrackPlayer::formatCheckFinished, &log, &TestLog::finish);
	QTimer::singleShot(0, &app, [&]() {
		if (options.contains(QStringLiteral("formats")))
			player.runFormatCheck();
		else if (options.contains(QStringLiteral("background")))
			player.runBackgroundTest(options.contains(QStringLiteral("effects")));
	});
	const int result = app.exec();
	session.stop();
	return result;
}
