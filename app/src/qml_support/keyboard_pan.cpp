#include "keyboard_pan.h"

#ifdef Q_OS_ANDROID
#include <QCoreApplication>
#include <QJniObject>
#endif

void KeyboardPan::setWindowPans(bool pans) const
{
#ifdef Q_OS_ANDROID
	const QJniObject context = QNativeInterface::QAndroidApplication::context();
	QJniObject::callStaticMethod<void>("org/albumdrive/AlbumDriveActivity", "setKeyboardPans",
		"(Landroid/content/Context;Z)V", context.object(), jboolean(pans));
#else
	Q_UNUSED(pans)
#endif
}
