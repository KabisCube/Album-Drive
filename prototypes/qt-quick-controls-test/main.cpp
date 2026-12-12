// Draws the raised-controls scene with Qt Quick and saves the frame, for comparison with the app's QPainter picture.
// Desktop usage: controls_test <scene folder> <output folder>
// On Android the scene is bundled as resources under :/scene and output goes to the app's private data folder.
// The scene folder holds scene.json and font.ttf from reference/make_reference.py.

#include "controls_geometry.h"

#include <QDir>
#include <QFile>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMap>
#include <QMetaProperty>
#include <QQuickItem>
#include <QQuickView>
#include <QSGRendererInterface>
#include <QStandardPaths>
#include <QStringList>
#include <QTextStream>
#include <QTimer>
#include <functional>

namespace {

// The name of a Shape's rendererType value, read from the Shape type's own enum at run time.
QString rendererName(const QQuickItem *shape)
{
	const QMetaObject *meta = shape->metaObject();
	const QMetaProperty property = meta->property(meta->indexOfProperty("rendererType"));
	const int value = property.read(shape).toInt();
	const char *key = property.isEnumType() ? property.enumerator().valueToKey(value) : nullptr;
	return key ? QString::fromLatin1(key) : QStringLiteral("value %1").arg(value);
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
	case QSGRendererInterface::Null: return QStringLiteral("Null");
	default: return QStringLiteral("other (%1)").arg(int(api));
	}
}

QStringList reportLines;

void report(const QString &line)
{
	reportLines.append(line);
	QTextStream(stdout) << line << Qt::endl;
#ifdef Q_OS_ANDROID
	qInfo().noquote() << line;  // stdout is not shown on Android; this goes to logcat
#endif
}

} // namespace

// font_support.configure_font_rendering: the app's own round font is drawn without hinting.
const QString kUnhintedFamily = QStringLiteral("Album Round");
const QString kInterfaceFontStyle = QStringLiteral("Bold");
constexpr int kInterfaceFontPointSize = 10;  // set_theme's QFontDatabase.font(family, 'Bold', 10)

int main(int argc, char *argv[])
{
#ifdef Q_OS_ANDROID
	// One scene pixel per screen pixel, like the reference picture.
	qputenv("QT_ENABLE_HIGHDPI_SCALING", "0");
#endif
	QGuiApplication app(argc, argv);
#ifdef Q_OS_ANDROID
	const QDir sceneFolder(QStringLiteral(":/scene"));
	const QDir outputFolder(QStandardPaths::writableLocation(QStandardPaths::AppDataLocation));
#else
	if (argc < 3) {
		report(QStringLiteral("usage: controls_test <scene folder> <output folder>"));
		return 2;
	}
	const QDir sceneFolder(QString::fromLocal8Bit(argv[1]));
	const QDir outputFolder(QString::fromLocal8Bit(argv[2]));
#endif
	outputFolder.mkpath(QStringLiteral("."));
	auto finish = [&](int failures) {
		QFile logFile(outputFolder.filePath(QStringLiteral("log.txt")));
		if (logFile.open(QIODevice::WriteOnly | QIODevice::Truncate))
			logFile.write(reportLines.join(QLatin1Char('\n')).toUtf8() + '\n');
		return failures;
	};

	QFile sceneFile(sceneFolder.filePath(QStringLiteral("scene.json")));
	if (!sceneFile.open(QIODevice::ReadOnly)) {
		report(QStringLiteral("FAIL cannot read %1").arg(sceneFile.fileName()));
		return finish(1);
	}
	const QJsonObject sceneJson = QJsonDocument::fromJson(sceneFile.readAll()).object();
	const int fontId = QFontDatabase::addApplicationFont(sceneFolder.filePath(sceneJson.value(QStringLiteral("font")).toString()));
	const QStringList families = QFontDatabase::applicationFontFamilies(fontId);
	if (families.isEmpty()) {
		report(QStringLiteral("FAIL could not load the button font"));
		return finish(1);
	}
	const QString family = families.first();
	if (family != sceneJson.value(QStringLiteral("fontFamily")).toString())
		report(QStringLiteral("WARNING font family %1 differs from the reference's %2").arg(family,
			sceneJson.value(QStringLiteral("fontFamily")).toString()));
	QFont buttonFont = QFontDatabase::font(family, kInterfaceFontStyle, kInterfaceFontPointSize);
	buttonFont.setStyleStrategy(QFont::StyleStrategy(QFont::ContextFontMerging | QFont::PreferAntialias));
	buttonFont.setHintingPreference(family == kUnhintedFamily ? QFont::PreferNoHinting : QFont::PreferDefaultHinting);

	QStringList warnings;
	const QVariantMap built = buildControlScene(sceneJson, buttonFont, warnings);
	const bool hasIcons = !built.value(QStringLiteral("icons")).toList().isEmpty();
	for (const QString &warning : warnings)
		report(QStringLiteral("WARNING %1").arg(warning));
	const QJsonArray view = sceneJson.value(QStringLiteral("view")).toArray();
	const int viewWidth = view[0].toInt();
	const int viewHeight = view[1].toInt();
	const QJsonObject theme = sceneJson.value(QStringLiteral("theme")).toObject();
	const QColor base = QColor(theme.value(QStringLiteral("themeBackground")).toString())
		.darker(sceneJson.value(QStringLiteral("baseShade")).toInt());
	const QVariantMap scene{
		{QStringLiteral("viewWidth"), viewWidth},
		{QStringLiteral("viewHeight"), viewHeight},
		{QStringLiteral("base"), base.name()},
		{QStringLiteral("fills"), built.value(QStringLiteral("fills"))},
		{QStringLiteral("icons"), built.value(QStringLiteral("icons"))},
	};
	// Icon scenes are drawn twice: icons through a texture like the app's QIcon pixmaps, then directly.
	struct RenderMode { QString name; bool iconLayer; };
	const QList<RenderMode> modes = hasIcons
		? QList<RenderMode>{{QStringLiteral("icons-through-texture"), true}, {QStringLiteral("icons-drawn-directly"), false}}
		: QList<RenderMode>{{QStringLiteral("controls"), true}};

	QQuickView quickView;
	quickView.setInitialProperties({{QStringLiteral("scene"), scene}, {QStringLiteral("iconLayer"), modes.first().iconLayer}});
	quickView.setResizeMode(QQuickView::SizeViewToRootObject);
	quickView.loadFromModule(QStringLiteral("ControlsTest"), QStringLiteral("Main"));
	if (quickView.status() != QQuickView::Ready) {
		for (const QQmlError &error : quickView.errors())
			report(QStringLiteral("FAIL QML: %1").arg(error.toString()));
		return finish(1);
	}

	int modeIndex = 0;
	int failures = 0;
	bool grabPending = false;
	QObject::connect(&quickView, &QQuickWindow::frameSwapped, &app, [&]() {
		if (grabPending || modeIndex >= modes.size())
			return;
		grabPending = true;
		// Grab on the next turn of the event loop, after this frame has fully gone out.
		QTimer::singleShot(0, &app, [&]() {
			if (modeIndex == 0) {
				report(QStringLiteral("Platform: %1, Qt runtime version %2").arg(QGuiApplication::platformName(),
					QString::fromLatin1(qVersion())));
				report(QStringLiteral("Graphics API: %1").arg(graphicsApiName(quickView.rendererInterface()->graphicsApi())));
				report(QStringLiteral("Device pixel ratio: %1").arg(quickView.devicePixelRatio()));
				QMap<QString, int> renderers;
				// Walk the visual tree: Repeater-made items are not QObject children of the items they sit in.
				std::function<void(QQuickItem *)> countShapes = [&](QQuickItem *item) {
					if (item->inherits("QQuickShape"))
						renderers[rendererName(item)] += 1;
					for (QQuickItem *child : item->childItems())
						countShapes(child);
				};
				countShapes(quickView.contentItem());
				for (auto entry = renderers.cbegin(); entry != renderers.cend(); ++entry)
					report(QStringLiteral("Shapes using %1: %2").arg(entry.key()).arg(entry.value()));
			}
			const QImage window = quickView.grabWindow();
			// The window can be larger than the scene (a phone is full screen); the scene sits at its top left.
			const QSize scenePixels = QSize(viewWidth, viewHeight) * quickView.devicePixelRatio();
			const QImage frame = window.copy(QRect(QPoint(0, 0), scenePixels));
			const QString outputPath = outputFolder.filePath(QStringLiteral("quick-%1.png").arg(modes[modeIndex].name));
			if (window.isNull() || frame.size() != scenePixels || !frame.save(outputPath)) {
				report(QStringLiteral("FAIL could not grab or save %1").arg(outputPath));
				failures += 1;
			} else {
				report(QStringLiteral("Saved %1x%2 frame to %3").arg(frame.width()).arg(frame.height()).arg(outputPath));
			}
			modeIndex += 1;
			grabPending = false;
			if (modeIndex >= modes.size()) {
				app.exit(finish(failures));
				return;
			}
			// Switching the mode changes the scene, which schedules the next frame and so the next grab.
			quickView.rootObject()->setProperty("iconLayer", modes[modeIndex].iconLayer);
		});
	});
	quickView.show();
	return app.exec();
}
