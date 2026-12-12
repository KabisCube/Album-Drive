// Runs Qt Quick versions of Album Drive's heaviest animations and reports frame times.
// Desktop usage: animation_test <scene folder> <output folder> [option ...]
// On Android the scene is bundled as resources under :/scene and output goes to the app's private data folder;
// options come from the launching intent's "testOptions" extra (adb shell am start ... --es testOptions "option ...").
// Qt's own applicationArguments extra is not used: Qt's loader reads it only in debuggable builds, and the test is
// meant to run as a release build.
// Options are "name" or "name=value"; Main.qml reads them from testOptions (scenes=..., variants).
// The scene folder is made by scene/make_scene.py.

#include "case_factory.h"
#include "frame_meter.h"
#include "scratch_images.h"
#include "test_log.h"

#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QJsonArray>
#include <QJsonObject>
#include <QLoggingCategory>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQuickView>
#include <QSGRendererInterface>
#include <QScreen>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>
#ifdef Q_OS_ANDROID
#include <QCoreApplication>
#include <QJniObject>
#include <QtCore/qcoreapplication_platform.h>
#endif

namespace {
// Desktop window size, in logical pixels (my choice: a common laptop-sized window).
constexpr int kDesktopWidth = 1280;
constexpr int kDesktopHeight = 800;
#ifdef Q_OS_ANDROID
// android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON (value read from the SDK's android.jar).
constexpr jint kFlagKeepScreenOn = 128;

// Keeps the screen on while the test's window is showing, so a long run is not paused by the screen timeout.
// This is a flag on the app's own window; no device setting changes, and it ends with the app.
void keepScreenOn()
{
	QNativeInterface::QAndroidApplication::runOnAndroidMainThread([]() {
		const QJniObject context = QNativeInterface::QAndroidApplication::context();
		const QJniObject window = context.callObjectMethod("getWindow", "()Landroid/view/Window;");
		if (window.isValid())
			window.callMethod<void>("addFlags", "(I)V", kFlagKeepScreenOn);
	});
}
#endif

// Desktop arguments before the options: the program name, the scene folder and the output folder.
constexpr int kFixedArguments = 3;

QStringList optionArgumentsOf(const QGuiApplication &app)
{
#ifdef Q_OS_ANDROID
	Q_UNUSED(app)
	// The activity that started the app, its intent, and that intent's "testOptions" string extra.
	const QJniObject context = QNativeInterface::QAndroidApplication::context();
	const QJniObject intent = context.callObjectMethod("getIntent", "()Landroid/content/Intent;");
	if (!intent.isValid())
		return {};
	const QJniObject extra = intent.callObjectMethod("getStringExtra", "(Ljava/lang/String;)Ljava/lang/String;",
		QJniObject::fromString(QStringLiteral("testOptions")).object<jstring>());
	return extra.isValid() ? QStringList{extra.toString()} : QStringList{};
#else
	return app.arguments().mid(kFixedArguments);
#endif
}

// "name=value" becomes {name: "value"}; a bare "name" becomes {name: true}.
QVariantMap parseOptions(const QStringList &arguments)
{
	QVariantMap options;
	for (const QString &argument : arguments) {
		for (const QString &word : argument.split(QLatin1Char(' '), Qt::SkipEmptyParts)) {
			const qsizetype equals = word.indexOf(QLatin1Char('='));
			if (equals < 0)
				options.insert(word, true);
			else
				options.insert(word.left(equals), word.mid(equals + 1));
		}
	}
	return options;
}

QString graphicsApiName(QSGRendererInterface::GraphicsApi api)
{
	switch (api) {
	case QSGRendererInterface::Software: return QStringLiteral("Software");
	case QSGRendererInterface::OpenGL: return QStringLiteral("OpenGL");
	case QSGRendererInterface::Direct3D11: return QStringLiteral("Direct3D 11");
	case QSGRendererInterface::Direct3D12: return QStringLiteral("Direct3D 12");
	case QSGRendererInterface::Vulkan: return QStringLiteral("Vulkan");
	case QSGRendererInterface::Metal: return QStringLiteral("Metal");
	default: return QStringLiteral("other (%1)").arg(int(api));
	}
}
} // namespace

int main(int argc, char *argv[])
{
	QGuiApplication app(argc, argv);
#ifdef Q_OS_ANDROID
	const QDir sceneFolder(QStringLiteral(":/scene"));
	const QUrl sceneUrl(QStringLiteral("qrc:/scene/"));
	const QDir outputFolder(QStandardPaths::writableLocation(QStandardPaths::AppDataLocation));
#else
	if (argc < 3) {
		QTextStream(stdout) << "usage: animation_test <scene folder> <output folder>" << Qt::endl;
		return 2;
	}
	const QDir sceneFolder(QString::fromLocal8Bit(argv[1]));
	const QUrl sceneUrl = QUrl::fromLocalFile(sceneFolder.absolutePath() + QLatin1Char('/'));
	const QDir outputFolder(QString::fromLocal8Bit(argv[2]));
#endif
	outputFolder.mkpath(QStringLiteral("."));
	TestLog testLog(outputFolder);

	QFile sceneFile(sceneFolder.filePath(QStringLiteral("scene.json")));
	if (!sceneFile.open(QIODevice::ReadOnly)) {
		testLog.line(QStringLiteral("FAIL cannot read %1").arg(sceneFile.fileName()));
		testLog.finish();
		return 1;
	}
	const QStringList optionArguments = optionArgumentsOf(app);
	const QVariantMap options = parseOptions(optionArguments);
	testLog.line(QStringLiteral("Options: %1").arg(optionArguments.isEmpty() ? QStringLiteral("none") : optionArguments.join(QLatin1Char(' '))));
	// qsgtiming: Qt's per-frame timings of the threaded render loop, for frame_phases.py (on the desktop
	// also set QT_FORCE_STDERR_LOGGING=1, or Qt may send them to the system journal instead of stderr).
	// gclog: the QML engine's garbage collector step timings (qt.qml.gc.stepExecution), to see whether collections line up with slow frames.
	QStringList filterRules;
	if (options.contains(QStringLiteral("qsgtiming")))
		filterRules << QStringLiteral("qt.scenegraph.time.renderloop=true");
	if (options.contains(QStringLiteral("gclog")))
		filterRules << QStringLiteral("qt.qml.gc.stepExecution=true");
	if (!filterRules.isEmpty())
		QLoggingCategory::setFilterRules(filterRules.join(QLatin1Char('\n')));
	const QJsonObject sceneJson = QJsonDocument::fromJson(sceneFile.readAll()).object();
	CaseFactory factory(sceneJson, sceneUrl);

	QQuickView quickView;
	quickView.setResizeMode(QQuickView::SizeRootObjectToView);
#ifdef Q_OS_ANDROID
	const QSize viewSize = QGuiApplication::primaryScreen()->size();  // full screen, logical pixels
#else
	const QSize viewSize(kDesktopWidth, kDesktopHeight);
	quickView.resize(viewSize);
#endif
	factory.setView(viewSize.width(), viewSize.height());
	FrameMeter meter(&quickView);
	quickView.rootContext()->setContextProperty(QStringLiteral("factory"), &factory);
	quickView.rootContext()->setContextProperty(QStringLiteral("meter"), &meter);
	quickView.rootContext()->setContextProperty(QStringLiteral("testLog"), &testLog);
	quickView.rootContext()->setContextProperty(QStringLiteral("testOptions"), options);
	quickView.engine()->addImageProvider(QStringLiteral("scratches"), new ScratchImages(sceneJson.value(QStringLiteral("albums")).toArray()));

	QObject::connect(&quickView, &QQuickWindow::sceneGraphInitialized, &app, [&]() {
		QTimer::singleShot(0, &app, [&]() {
			testLog.line(QStringLiteral("Platform: %1, Qt %2, graphics API %3, device pixel ratio %4, screen refresh %5 Hz")
				.arg(QGuiApplication::platformName(), QString::fromLatin1(qVersion()),
					graphicsApiName(quickView.rendererInterface()->graphicsApi()))
				.arg(quickView.devicePixelRatio()).arg(quickView.screen()->refreshRate()));
		});
	});
	quickView.loadFromModule(QStringLiteral("AnimationTest"), QStringLiteral("Main"));
	if (quickView.status() != QQuickView::Ready) {
		for (const QQmlError &error : quickView.errors())
			testLog.line(QStringLiteral("FAIL QML: %1").arg(error.toString()));
		testLog.finish();
		return 1;
	}
#ifdef Q_OS_ANDROID
	quickView.showFullScreen();
	keepScreenOn();
#else
	quickView.show();
#endif
	return app.exec();
}
