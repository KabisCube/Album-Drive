// Chooses Qt Quick's graphics API the way the rewrite would on Windows: OpenGL when the system can give a
// usable OpenGL context, Direct3D 11 otherwise. Elsewhere the fallback is Qt's own default (OpenGL on Linux).
// The choice has to be made before the first window exists (QQuickWindow::setGraphicsApi), so OpenGL is
// probed first with a context on an offscreen surface. Qt's RHI needs "OpenGL 2.1 / OpenGL ES 2.0 or newer"
// (QRhi documentation, https://doc.qt.io/qt-6/qrhi.html).
// Usage: graphics_api_test [option ...]
//   api=auto    (default) probe OpenGL, use it if usable, else fall back
//   api=opengl  use OpenGL without probing; api=d3d11 use Direct3D 11 (Windows); api=default leave it to Qt
//   probe=fail  pretend the OpenGL probe failed, to try the fallback on a system where OpenGL works
//   noflip      with Direct3D 11: set QT_D3D_NO_FLIP=1 (the older swap chain, no black strips while resizing)
//   check       quit after a few seconds of frames and print PASS or FAIL (otherwise the window stays open)
// Prints which API was asked for, what the probe found, which API the window really renders with, and any
// scene graph error.

#include <QElapsedTimer>
#include <QGuiApplication>
#include <QOffscreenSurface>
#include <QOpenGLContext>
#include <QOpenGLFunctions>
#include <QQmlContext>
#include <QQuickView>
#include <QSGRendererInterface>
#include <QTextStream>
#include <QTimer>

namespace {
constexpr int kMinimumDesktopMajor = 2;
constexpr int kMinimumDesktopMinor = 1;
constexpr int kMinimumEsMajor = 2;
constexpr int kCheckFrames = 120;          // frames to draw before a check passes
constexpr int kCheckTimeoutMs = 10000;     // a check fails when the frames have not come by then
constexpr int kWindowWidth = 480;
constexpr int kWindowHeight = 320;

QTextStream &out()
{
	static QTextStream stream(stdout);
	return stream;
}

void line(const QString &text)
{
	out() << text << Qt::endl;
}

QString apiName(QSGRendererInterface::GraphicsApi api)
{
	switch (api) {
	case QSGRendererInterface::OpenGL: return QStringLiteral("OpenGL");
	case QSGRendererInterface::Direct3D11: return QStringLiteral("Direct3D 11");
	case QSGRendererInterface::Direct3D12: return QStringLiteral("Direct3D 12");
	case QSGRendererInterface::Vulkan: return QStringLiteral("Vulkan");
	case QSGRendererInterface::Metal: return QStringLiteral("Metal");
	case QSGRendererInterface::Software: return QStringLiteral("Software");
	case QSGRendererInterface::Null: return QStringLiteral("Null");
	default: return QStringLiteral("other (%1)").arg(int(api));
	}
}

// True when an OpenGL context of a version Qt Quick can use can be created and made current.
bool openGlUsable()
{
	QOpenGLContext context;
	if (!context.create()) {
		line(QStringLiteral("probe: no OpenGL context could be created"));
		return false;
	}
	QOffscreenSurface surface;
	surface.setFormat(context.format());
	surface.create();
	if (!surface.isValid() || !context.makeCurrent(&surface)) {
		line(QStringLiteral("probe: the OpenGL context could not be made current"));
		return false;
	}
	QOpenGLFunctions *functions = context.functions();
	const auto text = [functions](GLenum name) {
		return QString::fromLatin1(reinterpret_cast<const char *>(functions->glGetString(name)));
	};
	const QSurfaceFormat format = context.format();
	const bool isEs = context.isOpenGLES();
	line(QStringLiteral("probe: %1 %2.%3, vendor \"%4\", renderer \"%5\", version \"%6\"")
		.arg(isEs ? QStringLiteral("OpenGL ES") : QStringLiteral("OpenGL")).arg(format.majorVersion()).arg(format.minorVersion())
		.arg(text(GL_VENDOR), text(GL_RENDERER), text(GL_VERSION)));
	const bool newEnough = isEs ? format.majorVersion() >= kMinimumEsMajor
		: (format.majorVersion() > kMinimumDesktopMajor
			|| (format.majorVersion() == kMinimumDesktopMajor && format.minorVersion() >= kMinimumDesktopMinor));
	context.doneCurrent();
	if (!newEnough)
		line(QStringLiteral("probe: too old for Qt Quick (needs OpenGL 2.1 or OpenGL ES 2.0)"));
	return newEnough;
}

QSGRendererInterface::GraphicsApi fallbackApi()
{
#ifdef Q_OS_WIN
	return QSGRendererInterface::Direct3D11;
#else
	return QSGRendererInterface::Unknown;  // Qt's default for the platform
#endif
}
} // namespace

int main(int argc, char *argv[])
{
	// The options are read before QGuiApplication, because QT_D3D_NO_FLIP must be set before Qt reads it.
	QStringList options;
	for (int index = 1; index < argc; ++index)
		options.append(QString::fromLocal8Bit(argv[index]));
	const auto optionValue = [&options](const QString &name, const QString &fallback) {
		for (const QString &option : options)
			if (option.startsWith(name + QLatin1Char('=')))
				return option.mid(name.size() + 1);
		return fallback;
	};
	const QString requested = optionValue(QStringLiteral("api"), QStringLiteral("auto"));
	const bool pretendProbeFails = optionValue(QStringLiteral("probe"), QString()) == QLatin1String("fail");
	const bool check = options.contains(QStringLiteral("check"));

	QGuiApplication app(argc, argv);
	line(QStringLiteral("Qt %1 on %2, options: %3").arg(QString::fromLatin1(qVersion()), QGuiApplication::platformName(),
		options.isEmpty() ? QStringLiteral("none") : options.join(QLatin1Char(' '))));

	QSGRendererInterface::GraphicsApi chosen = QSGRendererInterface::Unknown;
	if (requested == QLatin1String("auto")) {
		const bool usable = openGlUsable() && !pretendProbeFails;
		if (pretendProbeFails)
			line(QStringLiteral("probe: treated as failed (probe=fail)"));
		chosen = usable ? QSGRendererInterface::OpenGL : fallbackApi();
	} else if (requested == QLatin1String("opengl")) {
		chosen = QSGRendererInterface::OpenGL;
	} else if (requested == QLatin1String("d3d11")) {
		chosen = QSGRendererInterface::Direct3D11;
	} else if (requested != QLatin1String("default")) {
		line(QStringLiteral("FAIL unknown api=%1").arg(requested));
		return 2;
	}
	if (chosen == QSGRendererInterface::Direct3D11 && options.contains(QStringLiteral("noflip")))
		qputenv("QT_D3D_NO_FLIP", "1");
	if (chosen != QSGRendererInterface::Unknown)
		QQuickWindow::setGraphicsApi(chosen);
	line(QStringLiteral("asked for: %1").arg(chosen == QSGRendererInterface::Unknown ? QStringLiteral("Qt's default") : apiName(chosen)));

	QQuickView view;
	view.setResizeMode(QQuickView::SizeRootObjectToView);
	bool failed = false;
	QObject::connect(&view, &QQuickWindow::sceneGraphError, &view, [&failed](QQuickWindow::SceneGraphError, const QString &message) {
		failed = true;
		line(QStringLiteral("FAIL scene graph error: %1").arg(message));
	});
	int frames = 0;
	QElapsedTimer clock;
	QObject::connect(&view, &QQuickWindow::frameSwapped, &view, [&]() {
		if (frames++ == 0) {
			line(QStringLiteral("renders with: %1").arg(apiName(view.rendererInterface()->graphicsApi())));
			view.setTitle(QStringLiteral("Graphics API test: %1").arg(apiName(view.rendererInterface()->graphicsApi())));
		}
		if (check && frames == kCheckFrames) {
			line(QStringLiteral("PASS %1 frames in %2 ms").arg(frames).arg(clock.elapsed()));
			QCoreApplication::exit(failed ? 1 : 0);
		}
	});
	view.loadFromModule(QStringLiteral("GraphicsApiTest"), QStringLiteral("Main"));
	if (view.status() != QQuickView::Ready) {
		line(QStringLiteral("FAIL the QML did not load"));
		return 1;
	}
	view.resize(kWindowWidth, kWindowHeight);
	clock.start();
	view.show();
	if (check)
		QTimer::singleShot(kCheckTimeoutMs, &app, [&frames]() {
			line(QStringLiteral("FAIL only %1 frames in %2 ms").arg(frames).arg(kCheckTimeoutMs));
			QCoreApplication::exit(1);
		});
	return app.exec();
}
