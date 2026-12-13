// Checks which media buttons reach a Qt Quick app on Android, and that each press arrives once: headset
// buttons (wired and Bluetooth), the notification and lock screen controls, and keys sent with adb.
// Android only. Options come from the launching intent's "testOptions" extra:
//   adb shell am start -S -n org.albumdrive.mediakeystest/.MediaKeysActivity --es testOptions keys=forward
//   keys=accept   accept Qt's key events in the window (default: leave them unaccepted)
//   keys=forward  media keys the window gets (the app is in front) go straight to the MediaSession, not to Qt
//                 (android/src/org/albumdrive/mediakeystest/MediaKeysActivity.java)
// What each log line means is in media_keys_test.h. The log is also written to
// /sdcard/Android/data/org.albumdrive.mediakeystest/files/log.txt.

#include "media_keys_test.h"
#include "media_session.h"

#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QJniObject>
#include <QQmlContext>
#include <QQuickView>
#include <QStandardPaths>
#include <QtCore/qcoreapplication_platform.h>

namespace {
QJniObject androidContext()
{
	return QNativeInterface::QAndroidApplication::context();
}

QStringList optionWords()
{
	// Qt's own applicationArguments extra is read only by debuggable builds, so read our own extra.
	const QJniObject intent = androidContext().callObjectMethod("getIntent", "()Landroid/content/Intent;");
	if (!intent.isValid())
		return {};
	const QJniObject extra = intent.callObjectMethod("getStringExtra", "(Ljava/lang/String;)Ljava/lang/String;",
		QJniObject::fromString(QStringLiteral("testOptions")).object<jstring>());
	return extra.isValid() ? extra.toString().split(QLatin1Char(' '), Qt::SkipEmptyParts) : QStringList{};
}

// The app's external files folder, which adb can read without root.
QString externalFilesFolder()
{
	const QJniObject folder = androidContext().callObjectMethod("getExternalFilesDir", "(Ljava/lang/String;)Ljava/io/File;", nullptr);
	return folder.isValid() ? folder.callObjectMethod("getAbsolutePath", "()Ljava/lang/String;").toString()
		: QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
}

// The player is given a plain file, like the music files the app plays.
QString copiedTrack()
{
	const QDir data(QStandardPaths::writableLocation(QStandardPaths::AppDataLocation));
	data.mkpath(QStringLiteral("."));
	const QString target = data.filePath(QStringLiteral("track.flac"));
	if (!QFile::exists(target))
		QFile::copy(QStringLiteral(":/track.flac"), target);
	return target;
}
} // namespace

int main(int argc, char *argv[])
{
	QGuiApplication app(argc, argv);
	const QStringList options = optionWords();
	const QString logPath = QDir(externalFilesFolder()).filePath(QStringLiteral("log.txt"));

	MediaSession session;
	MediaKeysTest test(copiedTrack(), logPath, options.contains(QStringLiteral("keys=accept")),
		options.contains(QStringLiteral("keys=forward")), &session);
	test.line(QStringLiteral("Options: %1; log file %2").arg(options.isEmpty() ? QStringLiteral("none") : options.join(QLatin1Char(' ')), logPath));

	QQuickView view;
	view.rootContext()->setContextProperty(QStringLiteral("test"), &test);
	view.setResizeMode(QQuickView::SizeRootObjectToView);
	view.loadFromModule(QStringLiteral("MediaKeysTest"), QStringLiteral("Main"));
	if (view.status() != QQuickView::Ready) {
		for (const QQmlError &error : view.errors())
			test.line(QStringLiteral("FAIL QML: %1").arg(error.toString()));
		return 1;
	}
	view.showFullScreen();
	session.requestNotificationPermission();
	test.start();
	const int result = app.exec();
	session.stop();
	return result;
}
