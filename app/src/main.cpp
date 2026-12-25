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
#include "case/sleeve_store.h"
#include "controls/control_shapes.h"
#include "library/album_list_model.h"
#include "library/folder_browser.h"
#include "library/folder_listing.h"
#include "library/folder_probe.h"
#include "library/folder_search.h"
#include "playback/desktop_media.h"
#include "playback/interface_sounds.h"
#include "playback/playback.h"
#include "settings/app_settings.h"
#include "settings/app_updates.h"
#include "settings/error_log.h"
#include "settings/first_run_examples.h"
#include "settings/ui_scale.h"
#include "stats/listening_stats.h"
#include "stats/recap_albums.h"
#include "playback/recap_music.h"
#include "theme/theme_fade.h"
#include "interface_font.h"
#include "user_input.h"
#include "keyboard_pan.h"
#include "window_place.h"
#include "wheel_log.h"

#include <QCommandLineParser>
#include <QFont>
#include <QFontDatabase>
#include <QResource>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QDir>

#include <algorithm>

namespace {
const QString kUiFontFile = QStringLiteral(":/fonts/AlbumRound-Bold.ttf");
// The other bundled fonts the Font setting offers (main.load_fonts' catalog: the handwriting fonts; not the CJK
// fallback), by their path under assets/fonts, which is the setting's value for them.
const QStringList kBundledFontPaths{QStringLiteral("handwriting/AlbumMarker01-Regular.ttf"),
	QStringLiteral("handwriting/AlbumMarker02-Regular.ttf"), QStringLiteral("handwriting/AlbumMarker03-Regular.ttf")};
// font_support.load_round_fallbacks and font_families: Album Round's fallback for the characters it lacks.
const QString kRoundFallbackFile = QStringLiteral(":/fonts/cjk/ResourceHanRoundedSC-Bold.ttf");
const QString kRoundFamily = QStringLiteral("Album Round");
const QString kFontResourceFolder = QStringLiteral(":/fonts/");
const QString kHandwritingFolder = QStringLiteral("handwriting/");
// themes.VOLUME_DEFAULT, and the slider's range (a percentage).
constexpr int kDefaultVolumePercent = 100;
constexpr int kFullVolumePercent = 100;
}

int main(int argc, char **argv)
{
	// Qt reads its scale factor only while the application starts, so this must come first.
	UiScale::applyBeforeApp();
	QGuiApplication app(argc, argv);
	QGuiApplication::setApplicationName(QStringLiteral("Album Drive"));
	QGuiApplication::setApplicationVersion(QStringLiteral(ALBUM_DRIVE_VERSION));
	// install_error_log: errors.log and crash.log in the logs folder beside the program (app/build/logs for a build).
	ErrorLog::install(QDir(QCoreApplication::applicationDirPath()).filePath(QStringLiteral("logs")));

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
	const QCommandLineOption touchLayoutOption(QStringLiteral("touch-layout"),
		QStringLiteral("For checks: lay out as on Android, without scroll bars (Theme.scrollBars off)."));
	parser.addOption(touchLayoutOption);
#ifdef ALBUM_DRIVE_RELEASES_OPTION
	const QCommandLineOption releasesOption(QStringLiteral("releases"),
		QStringLiteral("Read the release list for Check for updates from this address instead of GitHub (for checks)."),
		QStringLiteral("url"));
	parser.addOption(releasesOption);
#endif
	parser.process(app);

	if (QFontDatabase::addApplicationFont(kUiFontFile) < 0)
		qWarning("Could not load %s", qPrintable(kUiFontFile));
	// Python gives the app font the families [Album Round, the fallback]; a substitute joins every Album Round
	// font's fallback list the same way (QFontDatabase's familyList), QML's text included.
	// Read where it lies in the program's resources (stored uncompressed): addApplicationFont would copy all 28 MB.
	const QResource roundFallbackResource(kRoundFallbackFile);
	const int roundFallback = roundFallbackResource.isValid()
			&& roundFallbackResource.compressionAlgorithm() == QResource::NoCompression
		? QFontDatabase::addApplicationFontFromData(QByteArray::fromRawData(
			reinterpret_cast<const char *>(roundFallbackResource.data()), qsizetype(roundFallbackResource.size())))
		: QFontDatabase::addApplicationFont(kRoundFallbackFile);
	const QStringList roundFallbacks = roundFallback < 0 ? QStringList()
		: QFontDatabase::applicationFontFamilies(roundFallback);
	if (roundFallback < 0)
		qWarning("Could not load %s", qPrintable(kRoundFallbackFile));
	QFont::insertSubstitutions(kRoundFamily, roundFallbacks);
	// load_app_font: Album Round until the Font setting is read (Theme applies it).
	InterfaceFont interfaceFont(roundFallbacks);
	interfaceFont.apply(kRoundFamily);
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
	// font_support.load_handwriting_fonts: the marker fonts, sorted by path, for the sleeves of albums without art.
	QList<HandwritingFont> handwritingFonts;
	for (const QVariant &bundled : bundledFonts) {
		const QVariantMap font = bundled.toMap();
		const QString path = font.value(QStringLiteral("id")).toString();
		if (!path.startsWith(kHandwritingFolder))
			continue;
		const QString family = font.value(QStringLiteral("family")).toString();
		const QStringList styles = QFontDatabase::styles(family);
		handwritingFonts.append({path.mid(kHandwritingFolder.size()), family, styles.isEmpty() ? QString() : styles.first()});
	}
	SleeveStore sleeves(handwritingFonts);
	AlbumListModel albums(&artworks, &sleeves);
	FolderBrowser folders;
	FolderListing folderListing;
	FolderProbe folderProbe;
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
	// The interface's sounds; silent in the development checks, which run on the user's own speakers.
	InterfaceSounds interfaceSounds;
	interfaceSounds.setAudible(!parser.isSet(driveOption));

	// Made before the engine, so they outlive the window that uses them.
	// Anything pressed, turned or touched (restoring the last run's place stops at once).
	UserInput userInput;
	KeyboardPan keyboardPan;
	// The system's media controls (MPRIS on Linux). Without a screen there is no desktop to show them, and the
	// development checks stay off the bus but for the route that checks them.
	DesktopMedia desktopMedia(&artworks);
	QObject::connect(&playback, &Playback::positionChanged, &desktopMedia,
		[&desktopMedia, &playback] { desktopMedia.positionMoved(playback.positionMs()); });
	if (QGuiApplication::platformName() != QLatin1String("offscreen")
		&& (!parser.isSet(driveOption) || parser.value(routeOption) == QLatin1String("mpris")))
		desktopMedia.start();
	WindowPlace windowPlace;
	// Check for updates; a build that installs them first removes the files the last update renamed aside.
	AppUpdates appUpdates;
#ifdef ALBUM_DRIVE_RELEASES_OPTION
	if (parser.isSet(releasesOption))
		appUpdates.setReleasesUrl(parser.value(releasesOption));
#endif
	if (appUpdates.canInstall())
		AppUpdates::removeReplacedFiles(QCoreApplication::applicationDirPath());
	UiScale uiScale;
	// The plays counted for the settings' Stats tab; the development checks count none but the route that checks it.
	ListeningStats listeningStats(&playback, &settings,
		!parser.isSet(driveOption) || parser.value(routeOption) == QLatin1String("stats"));
	// The recap: its cases' covers (kept apart from the grid's), and its music over the album's.
	ArtworkStore recapArtworks;
	RecapAlbums recapAlbums(&recapArtworks, &sleeves);
	RecapMusic recapMusic(&playback);
	// The recap's case is shaped and lit across the recap's own window, as the main window's cases are across it.
	CaseFactory recapFactory;

	QQmlApplicationEngine engine;
	// The engine owns and deletes the providers.
	engine.addImageProvider(QStringLiteral("artwork"), new ArtworkImages(&artworks));
	engine.addImageProvider(QStringLiteral("scratches"), new ScratchImages);
	engine.addImageProvider(QLatin1String(RecapAlbums::kImageProvider), new ArtworkImages(&recapArtworks));
	engine.addImageProvider(QStringLiteral("sleeve"), new SleeveImages(&sleeves));
	engine.addImageProvider(QLatin1String(FirstRunExamples::kName), new FirstRunExamples);
	engine.rootContext()->setContextProperty(QStringLiteral("albums"), &albums);
	engine.rootContext()->setContextProperty(QStringLiteral("sleeves"), &sleeves);
	engine.rootContext()->setContextProperty(QStringLiteral("folders"), &folders);
	engine.rootContext()->setContextProperty(QStringLiteral("folderListing"), &folderListing);
	engine.rootContext()->setContextProperty(QStringLiteral("folderProbe"), &folderProbe);
	engine.rootContext()->setContextProperty(QStringLiteral("folderSearch"), &folderSearch);
	engine.rootContext()->setContextProperty(QStringLiteral("factory"), &factory);
	engine.rootContext()->setContextProperty(QStringLiteral("playback"), &playback);
	engine.rootContext()->setContextProperty(QStringLiteral("themeColors"), &themeColors);
	engine.rootContext()->setContextProperty(QStringLiteral("controls"), &controls);
	engine.rootContext()->setContextProperty(QStringLiteral("appSettings"), &settings);
	engine.rootContext()->setContextProperty(QStringLiteral("openLayout"), &openLayout);
	engine.rootContext()->setContextProperty(QStringLiteral("bundledFonts"), bundledFonts);
	engine.rootContext()->setContextProperty(QStringLiteral("wheelLog"), &wheelLog);
	engine.rootContext()->setContextProperty(QStringLiteral("interfaceSounds"), &interfaceSounds);
	engine.rootContext()->setContextProperty(QStringLiteral("driveFolder"), parser.value(driveOption));
	engine.rootContext()->setContextProperty(QStringLiteral("driveFrames"), parser.isSet(framesOption));
	engine.rootContext()->setContextProperty(QStringLiteral("driveRoute"), parser.value(routeOption));
	engine.rootContext()->setContextProperty(QStringLiteral("touchLayoutForced"), parser.isSet(touchLayoutOption));
	// The volume the last run ended with (PlayerWindow: volume, VOLUME_DEFAULT), through audio_levels.volume_gain's
	// square-law taper; silent in the development checks.
	const double volumeShare = std::clamp(settings.value(QStringLiteral("volume"), kDefaultVolumePercent).toDouble(),
		0.0, double(kFullVolumePercent)) / kFullVolumePercent;
	playback.setVolume(parser.isSet(driveOption) ? 0 : volumeShare * volumeShare);
	engine.rootContext()->setContextProperty(QStringLiteral("userInput"), &userInput);
	engine.rootContext()->setContextProperty(QStringLiteral("keyboardPan"), &keyboardPan);
	engine.rootContext()->setContextProperty(QStringLiteral("desktopMedia"), &desktopMedia);
	engine.rootContext()->setContextProperty(QStringLiteral("windowPlace"), &windowPlace);
	engine.rootContext()->setContextProperty(QStringLiteral("appUpdates"), &appUpdates);
	engine.rootContext()->setContextProperty(QStringLiteral("uiScale"), &uiScale);
	engine.rootContext()->setContextProperty(QStringLiteral("interfaceFont"), &interfaceFont);
	engine.rootContext()->setContextProperty(QStringLiteral("listeningStats"), &listeningStats);
	engine.rootContext()->setContextProperty(QStringLiteral("recapAlbums"), &recapAlbums);
	engine.rootContext()->setContextProperty(QStringLiteral("recapMusic"), &recapMusic);
	engine.rootContext()->setContextProperty(QStringLiteral("recapFactory"), &recapFactory);
	// show_pending_recap at start and every minute; not in the development checks but for the route that checks it.
	engine.rootContext()->setContextProperty(QStringLiteral("recapChecks"),
		!parser.isSet(driveOption) || parser.value(routeOption) == QLatin1String("recap"));
	// show_first_run_setup when the settings ask for it; not in the development checks but for the route that checks
	// it.
	engine.rootContext()->setContextProperty(QStringLiteral("firstRunChecks"),
		!parser.isSet(driveOption) || parser.value(routeOption) == QLatin1String("firstrun"));
	QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); },
		Qt::QueuedConnection);
	// The app's own frame has rounded corners, which need a see-through window; it has to be asked for before the
	// window is made, and is asked for with the system's frame too so the frame can be switched while running.
	QQuickWindow::setDefaultAlphaBuffer(true);
	// Text drawn as the system draws it (QPainter's glyphs, as the Python app's widgets draw theirs), not Qt Quick's
	// own: Qt Quick's adds coloured fringes to the letters and differs from the Python app's text.
	QQuickWindow::setTextRenderType(QQuickWindow::NativeTextRendering);
	engine.loadFromModule("AlbumDrive", "Main");
	const int exitCode = app.exec();
	// Restarting only now means the closing window has saved and synced every setting.
	uiScale.restartIfRequested();
	return exitCode;
}
