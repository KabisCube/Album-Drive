// Checks media keys on Windows through the system media controls (SystemMediaTransportControls): a small player
// window registers with them, shows its track in Windows' media overlay and obeys play/pause, next, previous and
// seeking from the keyboard's media keys, the overlay and the taskbar's media flyout.
// Usage: media_keys_test <music files ...>           the window stays open for trying the keys by hand
//        media_keys_test check <music files ...>     press the buttons through Windows' session manager, then quit
//        media_keys_test shortcut create|remove     a Start menu shortcut with the test's app id, from which Windows
//                                                   takes the name and icon shown in its media controls
// The window lists every press it receives and whether it came from the media controls or as a Qt key event.

#include "media_controls.h"
#include "player.h"
#include "session_checks.h"

#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QQmlContext>
#include <QQuickView>
#include <QTimer>

#include <windows.h>
#include <shobjidl.h>
#include <shlobj.h>
#include <propkey.h>
#include <propvarutil.h>

#include <cstdio>

namespace {
const QString kAppId = QStringLiteral("AlbumDrive.MediaKeysTest");
const QString kShortcutName = QStringLiteral("Album Drive - media keys test.lnk");
constexpr int kWindowWidth = 720;
constexpr int kWindowHeight = 480;

QString shortcutPath()
{
	PWSTR programs = nullptr;
	if (FAILED(SHGetKnownFolderPath(FOLDERID_Programs, 0, nullptr, &programs)))
		return {};
	const QString folder = QString::fromWCharArray(programs);
	CoTaskMemFree(programs);
	return QDir(folder).filePath(kShortcutName);
}

int createShortcut()
{
	const QString target = QDir::toNativeSeparators(QCoreApplication::applicationFilePath());
	const QString path = QDir::toNativeSeparators(shortcutPath());
	CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
	IShellLinkW *link = nullptr;
	HRESULT result = CoCreateInstance(CLSID_ShellLink, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&link));
	if (SUCCEEDED(result))
		result = link->SetPath(reinterpret_cast<LPCWSTR>(target.utf16()));
	IPropertyStore *properties = nullptr;
	if (SUCCEEDED(result))
		result = link->QueryInterface(IID_PPV_ARGS(&properties));
	PROPVARIANT appId;
	if (SUCCEEDED(result))
		result = InitPropVariantFromString(reinterpret_cast<LPCWSTR>(kAppId.utf16()), &appId);
	if (SUCCEEDED(result)) {
		result = properties->SetValue(PKEY_AppUserModel_ID, appId);
		PropVariantClear(&appId);
	}
	if (SUCCEEDED(result))
		result = properties->Commit();
	IPersistFile *file = nullptr;
	if (SUCCEEDED(result))
		result = link->QueryInterface(IID_PPV_ARGS(&file));
	if (SUCCEEDED(result))
		result = file->Save(reinterpret_cast<LPCWSTR>(path.utf16()), TRUE);
	if (file)
		file->Release();
	if (properties)
		properties->Release();
	if (link)
		link->Release();
	CoUninitialize();
	std::printf("%s %s\n", SUCCEEDED(result) ? "created" : "FAIL could not create", qPrintable(path));
	return SUCCEEDED(result) ? 0 : 1;
}

int removeShortcut()
{
	const QString path = shortcutPath();
	const bool removed = QFile::remove(path);
	std::printf("%s %s\n", removed ? "removed" : "FAIL could not remove", qPrintable(QDir::toNativeSeparators(path)));
	return removed ? 0 : 1;
}
}

int main(int argc, char *argv[])
{
	SetCurrentProcessExplicitAppUserModelID(reinterpret_cast<LPCWSTR>(kAppId.utf16()));
	QGuiApplication app(argc, argv);
	QStringList files = app.arguments().mid(1);
	if (files.size() == 2 && files[0] == QStringLiteral("shortcut"))
		return files[1] == QStringLiteral("create") ? createShortcut() : removeShortcut();
	const bool checking = !files.isEmpty() && files.first() == QStringLiteral("check");
	if (checking)
		files.removeFirst();
	if (files.isEmpty()) {
		std::printf("usage: media_keys_test [check] <music files ...>\n");
		return 2;
	}

	QQuickView view;
	view.setTitle(QStringLiteral("Album Drive - media keys test"));
	view.setResizeMode(QQuickView::SizeRootObjectToView);
	view.resize(kWindowWidth, kWindowHeight);
	MediaControls controls(&view);
	if (!controls.isReady()) {
		std::printf("FAIL media controls: %s\n", qPrintable(controls.failure()));
		return 1;
	}
	Player player(files, &controls, checking);
	view.rootContext()->setContextProperty(QStringLiteral("player"), &player);
	view.loadFromModule("MediaKeysTest", "Main");
	if (view.status() == QQuickView::Error)
		return 1;
	view.show();
	if (!checking)
		return app.exec();

	int failures = 0;
	QTimer::singleShot(0, &app, [&]() {
		SessionChecks checks(&player, kAppId);
		failures = checks.run();
		for (const QString &line : checks.lines())
			std::printf("%s\n", qPrintable(line));
		std::printf("%d failed\n", failures);
		app.quit();
	});
	app.exec();
	return failures;
}
