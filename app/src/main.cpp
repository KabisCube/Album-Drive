// Album Drive.
// Usage: album-drive [--music <folder>] [--drive <folder> [--frames] [--route <name>]]
//   --music  the music folder to open (default: the system's music folder). The app only reads it.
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
#include "playback/playback.h"
#include "theme/theme_fade.h"

#include <QCommandLineParser>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QStandardPaths>

namespace {
const QString kUiFontFile = QStringLiteral(":/fonts/AlbumRound-Bold.ttf");
}

int main(int argc, char **argv)
{
	QGuiApplication app(argc, argv);
	QGuiApplication::setApplicationName(QStringLiteral("Album Drive"));

	QCommandLineParser parser;
	parser.addHelpOption();
	const QCommandLineOption musicOption(QStringLiteral("music"), QStringLiteral("The music folder to open."), QStringLiteral("folder"),
		QStandardPaths::writableLocation(QStandardPaths::MusicLocation));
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
	parser.process(app);

	if (QFontDatabase::addApplicationFont(kUiFontFile) < 0)
		qWarning("Could not load %s", qPrintable(kUiFontFile));

	ArtworkStore artworks;
	AlbumListModel albums(&artworks);
	FolderBrowser folders;
	folders.setRootPath(parser.value(musicOption));
	CaseFactory factory;
	Playback playback;
	ThemeFade themeColors(&artworks);
	ControlShapes controls;
	OpenAlbumLayout openLayout;

	QQmlApplicationEngine engine;
	// The engine owns and deletes the providers.
	engine.addImageProvider(QStringLiteral("artwork"), new ArtworkImages(&artworks));
	engine.addImageProvider(QStringLiteral("scratches"), new ScratchImages);
	engine.rootContext()->setContextProperty(QStringLiteral("albums"), &albums);
	engine.rootContext()->setContextProperty(QStringLiteral("folders"), &folders);
	engine.rootContext()->setContextProperty(QStringLiteral("factory"), &factory);
	engine.rootContext()->setContextProperty(QStringLiteral("playback"), &playback);
	engine.rootContext()->setContextProperty(QStringLiteral("themeColors"), &themeColors);
	engine.rootContext()->setContextProperty(QStringLiteral("controls"), &controls);
	engine.rootContext()->setContextProperty(QStringLiteral("openLayout"), &openLayout);
	engine.rootContext()->setContextProperty(QStringLiteral("driveFolder"), parser.value(driveOption));
	engine.rootContext()->setContextProperty(QStringLiteral("driveFrames"), parser.isSet(framesOption));
	engine.rootContext()->setContextProperty(QStringLiteral("driveRoute"), parser.value(routeOption));
	if (parser.isSet(driveOption))
		playback.setVolume(0);
	QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); },
		Qt::QueuedConnection);
	engine.loadFromModule("AlbumDrive", "Main");
	return app.exec();
}
