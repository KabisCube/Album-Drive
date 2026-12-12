// Draws the three test cases with Qt Quick and saves the frames, for comparison with the app's QPainter picture.
// Three frames are saved: the case shell drawn through a texture like the app does; drawn directly; and drawn
// directly with the scratches as one QPainter-made image per case (as the app's scratch_overlay) instead of Shapes.
// Desktop usage: case_test <scene folder> <output folder>
// On Android the scene is bundled as resources under :/scene and output goes to the app's private data folder.
// The scene folder holds scene.json and artwork.png from reference/make_reference.py.

#include "case_geometry.h"

#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMap>
#include <functional>
#include <QMetaProperty>
#include <QQmlEngine>
#include <QQuickImageProvider>
#include <QQuickItem>
#include <QQuickView>
#include <QStandardPaths>
#include <QStringList>
#include <QSGRendererInterface>
#include <QTextStream>
#include <QTimer>
#include <QUrl>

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

struct RenderMode
{
	QString name;
	bool textureLayer;
	bool scratchImage;
};

const RenderMode kRenderModes[] = {
	{QStringLiteral("shell-through-texture"), true, false},
	{QStringLiteral("shell-drawn-directly"), false, false},
	{QStringLiteral("scratches-as-image"), false, true},
};

// image://scratches/<case index>: that case's scratch overlay, painted like case_finish.scratch_overlay.
class ScratchImages : public QQuickImageProvider
{
public:
	explicit ScratchImages(const QJsonArray &cases) : QQuickImageProvider(QQuickImageProvider::Image), m_cases(cases) {}
	QImage requestImage(const QString &id, QSize *size, const QSize &) override
	{
		bool isNumber = false;
		const int index = id.toInt(&isNumber);
		if (!isNumber || index < 0 || index >= m_cases.size())
			return {};
		const QImage overlay = paintScratchOverlay(m_cases.at(index).toObject().value(QStringLiteral("scratches")).toArray());
		if (size)
			*size = overlay.size();
		return overlay;
	}

private:
	QJsonArray m_cases;
};
constexpr int kRenderModeCount = int(sizeof(kRenderModes) / sizeof(kRenderModes[0]));

} // namespace

int main(int argc, char *argv[])
{
#ifdef Q_OS_ANDROID
	// One scene pixel per screen pixel, like the reference picture; without this the phone scales by ~2.6.
	qputenv("QT_ENABLE_HIGHDPI_SCALING", "0");
#endif
	QGuiApplication app(argc, argv);
#ifdef Q_OS_ANDROID
	const QDir sceneFolder(QStringLiteral(":/scene"));
	const QDir outputFolder(QStandardPaths::writableLocation(QStandardPaths::AppDataLocation));
#else
	if (argc < 3) {
		report(QStringLiteral("usage: case_test <scene folder> <output folder>"));
		return 2;
	}
	const QDir sceneFolder(QString::fromLocal8Bit(argv[1]));
	const QDir outputFolder(QString::fromLocal8Bit(argv[2]));
#endif
	outputFolder.mkpath(QStringLiteral("."));

	QFile sceneFile(sceneFolder.filePath(QStringLiteral("scene.json")));
	if (!sceneFile.open(QIODevice::ReadOnly)) {
		report(QStringLiteral("FAIL cannot read %1").arg(sceneFile.fileName()));
		return 1;
	}
	const QJsonObject sceneJson = QJsonDocument::fromJson(sceneFile.readAll()).object();
	const QJsonArray view = sceneJson.value(QStringLiteral("view")).toArray();
	const int viewWidth = view[0].toInt();
	const int viewHeight = view[1].toInt();
	const QString artworkPath = sceneFolder.filePath(sceneJson.value(QStringLiteral("artwork")).toString());
	// Resource paths start with ':' and load through qrc: URLs; everything else is a local file.
	const QString artworkUrl = artworkPath.startsWith(QLatin1Char(':'))
		? QStringLiteral("qrc") + artworkPath : QUrl::fromLocalFile(artworkPath).toString();

	QVariantList cases;
	for (const QJsonValue &caseValue : sceneJson.value(QStringLiteral("cases")).toArray())
		cases.append(buildCase(caseValue.toObject(), sceneJson));
	const QVariantMap scene{
		{QStringLiteral("viewWidth"), viewWidth},
		{QStringLiteral("viewHeight"), viewHeight},
		{QStringLiteral("background"), sceneJson.value(QStringLiteral("background")).toString()},
		{QStringLiteral("texture"), buildCaseTexture(sceneJson, artworkUrl)},
		{QStringLiteral("cases"), cases},
	};

	QQuickView quickView;
	quickView.setInitialProperties({{QStringLiteral("scene"), scene},
									{QStringLiteral("textureLayer"), kRenderModes[0].textureLayer},
									{QStringLiteral("scratchImage"), kRenderModes[0].scratchImage}});
	quickView.engine()->addImageProvider(QStringLiteral("scratches"),
		new ScratchImages(sceneJson.value(QStringLiteral("cases")).toArray()));
	quickView.setResizeMode(QQuickView::SizeViewToRootObject);
	quickView.loadFromModule(QStringLiteral("CaseTest"), QStringLiteral("Main"));
	if (quickView.status() != QQuickView::Ready) {
		for (const QQmlError &error : quickView.errors())
			report(QStringLiteral("FAIL QML: %1").arg(error.toString()));
		return 1;
	}

	int modeIndex = 0;
	int failures = 0;
	bool grabPending = false;
	auto grabCurrentMode = [&]() {
		const RenderMode &mode = kRenderModes[modeIndex];
		const QImage window = quickView.grabWindow();
		// The window can be larger than the scene (a phone is full screen); the scene sits at its top left.
		const QSize scenePixels = QSize(viewWidth, viewHeight) * quickView.devicePixelRatio();
		const QImage frame = window.copy(QRect(QPoint(0, 0), scenePixels));
		const QString outputPath = outputFolder.filePath(QStringLiteral("quick-%1.png").arg(mode.name));
		if (window.isNull() || frame.size() != scenePixels || !frame.save(outputPath)) {
			report(QStringLiteral("FAIL could not grab or save %1 (window %2x%3)").arg(outputPath)
				.arg(window.width()).arg(window.height()));
			failures += 1;
		} else {
			report(QStringLiteral("Saved %1: %2x%3 frame to %4").arg(mode.name).arg(frame.width()).arg(frame.height()).arg(outputPath));
		}
	};
	auto finish = [&]() {
		QFile logFile(outputFolder.filePath(QStringLiteral("log.txt")));
		if (logFile.open(QIODevice::WriteOnly | QIODevice::Truncate))
			logFile.write(reportLines.join(QLatin1Char('\n')).toUtf8() + '\n');
		app.exit(failures);
	};

	QObject::connect(&quickView, &QQuickWindow::frameSwapped, &app, [&]() {
		if (grabPending || modeIndex >= kRenderModeCount)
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
			grabCurrentMode();
			modeIndex += 1;
			grabPending = false;
			if (modeIndex >= kRenderModeCount) {
				finish();
				return;
			}
			// Switching the mode changes the scene, which schedules the next frame and so the next grab.
			quickView.rootObject()->setProperty("textureLayer", kRenderModes[modeIndex].textureLayer);
			quickView.rootObject()->setProperty("scratchImage", kRenderModes[modeIndex].scratchImage);
		});
	});
	quickView.show();
	return app.exec();
}
