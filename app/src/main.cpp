// Album Drive.
// Usage: album-drive [--music <folder>] [--frame app|system] [--drive <folder> [--frames] [--route <name>]]
//   --music  this run only, nothing saved: the music folder to open instead of the saved library (Settings, Root
//            folder; the home folder's Music until one is chosen). The app only reads it.
//   --frame  this run only, nothing saved: the app's own window frame (app) or the system's (system).
//   --drive  development check: takes the window through the case's routes (Drive.qml), saves a picture of each
//            step into the folder, and quits. Playback is muted.
//   --frames development check, with --drive: takes no pictures and logs every slow frame with its step instead.
//   --route  with --drive: cases (the case's routes, the default) or layout (the open album at several window sizes).

#include "case/case_factory.h"
#include "case/case_images.h"
#include "case/open_album_layout.h"
#include "controls/control_shapes.h"
#include "library/album_list_model.h"
#include "library/folder_browser.h"
#include "library/folder_listing.h"
#include "library/folder_search.h"
#include "playback/playback.h"
#include "settings/app_settings.h"
#include "theme/theme_fade.h"
#include "wheel_log.h"

#include <QCommandLineParser>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QDir>

namespace {
const QString kUiFontFile = QStringLiteral(":/fonts/AlbumRound-Bold.ttf");
// The other bundled fonts the Font setting offers (main.load_fonts' catalog: the handwriting fonts; not the CJK
// fallback), by their path under assets/fonts, which is the setting's value for them.
const QStringList kBundledFontPaths{QStringLiteral("handwriting/AlbumMarker01-Regular.ttf"),
	QStringLiteral("handwriting/AlbumMarker02-Regular.ttf"), QStringLiteral("handwriting/AlbumMarker03-Regular.ttf")};
const QString kFontResourceFolder = QStringLiteral(":/fonts/");
}

int main(int argc, char **argv)
{
	QGuiApplication app(argc, argv);
	QGuiApplication::setApplicationName(QStringLiteral("Album Drive"));
	QGuiApplication::setApplicationVersion(QStringLiteral(ALBUM_DRIVE_VERSION));

	QCommandLineParser parser;
	parser.addHelpOption();
	const QCommandLineOption musicOption(QStringLiteral("music"),
		QStringLiteral("For this run only: the music folder to open instead of the saved library."), QStringLiteral("folder"));
	parser.addOption(musicOption);
	const QCommandLineOption driveOption(QStringLiteral("drive"), QStringLiteral("Save pictures of the case's routes here, then quit."),
		QStringLiteral("folder"));
	parser.addOption(driveOption);
	const QCommandLineOption framesOption(QStringLiteral("frames"),
		QStringLiteral("With --drive: log slow frames instead of saving pictures."));
	parser.addOption(framesOption);
	const QCommandLineOption routeOption(QStringLiteral("route"),
		QStringLiteral("With --drive: the steps to take, cases (default) or layout (the open album at several window sizes)."),
		QStringLiteral("name"), QStringLiteral("cases"));
	parser.addOption(routeOption);
	const QCommandLineOption frameOption(QStringLiteral("frame"),
		QStringLiteral("For this run only: the app's own window frame (app) or the system's (system)."), QStringLiteral("app|system"));
	parser.addOption(frameOption);
	parser.process(app);

	if (QFontDatabase::addApplicationFont(kUiFontFile) < 0)
		qWarning("Could not load %s", qPrintable(kUiFontFile));
	// Each bundled font as {id, family}: a file with more than one family gives each its own id (path::family).
	QVariantList bundledFonts;
	for (const QString &path : kBundledFontPaths) {
		const int loaded = QFontDatabase::addApplicationFont(kFontResourceFolder + path);
		if (loaded < 0) {
			qWarning("Could not load %s", qPrintable(path));
			continue;
		}
		const QStringList families = QFontDatabase::applicationFontFamilies(loaded);
		for (const QString &family : families)
			bundledFonts.append(QVariantMap{{QStringLiteral("id"), families.size() > 1 ? path + QStringLiteral("::") + family : path},
				{QStringLiteral("family"), family}});
	}

	ArtworkStore artworks;
	AlbumListModel albums(&artworks);
	FolderBrowser folders;
	FolderListing folderListing;
	FolderSearch folderSearch;
	CaseFactory factory;
	Playback playback;
	ThemeFade themeColors(&artworks);
	ControlShapes controls;
	AppSettings settings;
	if (parser.isSet(frameOption))
		settings.overrideSystemWindowFrame(parser.value(frameOption) == QLatin1String("system"));
	if (parser.isSet(musicOption))
		settings.overrideLibrary(QDir(parser.value(musicOption)).absolutePath());
	folders.setRootPath(settings.libraryRoot());
	OpenAlbumLayout openLayout;
	// ALBUM_DRIVE_WHEEL_LOG: the scroll diagnostic (off unless set).
	WheelLog wheelLog;

	QQmlApplicationEngine engine;
	// The engine owns and deletes the providers.
	engine.addImageProvider(QStringLiteral("artwork"), new ArtworkImages(&artworks));
	engine.addImageProvider(QStringLiteral("scratches"), new ScratchImages);
	engine.rootContext()->setContextProperty(QStringLiteral("albums"), &albums);
	engine.rootContext()->setContextProperty(QStringLiteral("folders"), &folders);
	engine.rootContext()->setContextProperty(QStringLiteral("folderListing"), &folderListing);
	engine.rootContext()->setContextProperty(QStringLiteral("folderSearch"), &folderSearch);
	engine.rootContext()->setContextProperty(QStringLiteral("factory"), &factory);
	engine.rootContext()->setContextProperty(QStringLiteral("playback"), &playback);
	engine.rootContext()->setContextProperty(QStringLiteral("themeColors"), &themeColors);
	engine.rootContext()->setContextProperty(QStringLiteral("controls"), &controls);
	engine.rootContext()->setContextProperty(QStringLiteral("appSettings"), &settings);
	engine.rootContext()->setContextProperty(QStringLiteral("openLayout"), &openLayout);
	engine.rootContext()->setContextProperty(QStringLiteral("bundledFonts"), bundledFonts);
	engine.rootContext()->setContextProperty(QStringLiteral("wheelLog"), &wheelLog);
	engine.rootContext()->setContextProperty(QStringLiteral("driveFolder"), parser.value(driveOption));
	engine.rootContext()->setContextProperty(QStringLiteral("driveFrames"), parser.isSet(framesOption));
	engine.rootContext()->setContextProperty(QStringLiteral("driveRoute"), parser.value(routeOption));
	if (parser.isSet(driveOption))
		playback.setVolume(0);
	QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); },
		Qt::QueuedConnection);
	// The app's own frame has rounded corners, which need a see-through window; it has to be asked for before the
	// window is made, and is asked for with the system's frame too so the frame can be switched while running.
	QQuickWindow::setDefaultAlphaBuffer(true);
	// Text drawn as the system draws it (QPainter's glyphs, as the Python app's widgets draw theirs), not Qt Quick's
	// own: Qt Quick's adds coloured fringes to the letters and differs from the Python app's text.
	QQuickWindow::setTextRenderType(QQuickWindow::NativeTextRendering);
	engine.loadFromModule("AlbumDrive", "Main");
	return app.exec();
}
