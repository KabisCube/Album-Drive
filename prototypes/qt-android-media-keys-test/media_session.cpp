#include "media_session.h"

#include <QPointer>

#ifdef Q_OS_ANDROID
#include <QCoreApplication>
#include <QJniEnvironment>
#include <QJniObject>
#include <QMetaObject>
#include <QtCore/qcoreapplication_platform.h>
#endif

namespace {
#ifdef Q_OS_ANDROID
constexpr char kServiceClass[] = "org/albumdrive/mediakeystest/MediaService";
constexpr jint kNotificationPermissionRequest = 1;  // our own request code; nothing reads the answer back
QPointer<MediaSession> g_session;  // where nativeCommand delivers; set while a MediaSession exists

// Called by Java on Android's main thread; hands the command to the Qt thread that owns the session.
void JNICALL nativeCommand(JNIEnv *, jclass, jstring command)
{
	const QString text = QJniObject(command).toString();
	if (g_session)
		QMetaObject::invokeMethod(g_session.data(), [text]() {
			if (g_session)
				emit g_session->command(text);
		}, Qt::QueuedConnection);
}

QJniObject androidContext()
{
	return QNativeInterface::QAndroidApplication::context();
}
#endif
} // namespace

MediaSession::MediaSession(QObject *parent) : QObject(parent)
{
#ifdef Q_OS_ANDROID
	g_session = this;
	const JNINativeMethod methods[] = {
		{"nativeCommand", "(Ljava/lang/String;)V", reinterpret_cast<void *>(nativeCommand)},
	};
	QJniEnvironment environment;
	if (!environment.registerNativeMethods(kServiceClass, methods, std::size(methods)))
		qWarning("MediaSession: could not register MediaService.nativeCommand");
#endif
}

MediaSession::~MediaSession()
{
#ifdef Q_OS_ANDROID
	g_session = nullptr;
#endif
}

void MediaSession::start()
{
#ifdef Q_OS_ANDROID
	QJniObject::callStaticMethod<void>(kServiceClass, "start", "(Landroid/content/Context;)V", androidContext().object());
#endif
}

void MediaSession::stop()
{
#ifdef Q_OS_ANDROID
	QJniObject::callStaticMethod<void>(kServiceClass, "stop", "(Landroid/content/Context;)V", androidContext().object());
#endif
}

void MediaSession::update(const QString &title, bool playing, qint64 positionMs, qint64 durationMs)
{
#ifdef Q_OS_ANDROID
	QJniObject::callStaticMethod<void>(kServiceClass, "update", "(Ljava/lang/String;ZJJ)V",
		QJniObject::fromString(title).object<jstring>(), jboolean(playing), jlong(positionMs), jlong(durationMs));
#else
	Q_UNUSED(title) Q_UNUSED(playing) Q_UNUSED(positionMs) Q_UNUSED(durationMs)
#endif
}

void MediaSession::requestNotificationPermission()
{
#ifdef Q_OS_ANDROID
	QJniEnvironment environment;
	const jclass stringClass = environment.findClass("java/lang/String");
	jobjectArray permissions = environment->NewObjectArray(1, stringClass,
		QJniObject::fromString(QStringLiteral("android.permission.POST_NOTIFICATIONS")).object<jstring>());
	androidContext().callMethod<void>("requestPermissions", "([Ljava/lang/String;I)V", permissions, kNotificationPermissionRequest);
	environment->DeleteLocalRef(permissions);
#endif
}
