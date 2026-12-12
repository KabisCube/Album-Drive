// Checks the Windows-only parts of Album Drive in Qt Quick and C++: the app's own window frame
// (src/window_frame.py), the taskbar thumbnail buttons (src/windows_taskbar.py) and the window's taskbar identity
// (src/windows_identity.py).
// Usage: windows_test <output folder> [option ...]
// Options:
//   check      run the automatic checks (frame_checks.cpp), write log.txt and pictures, then quit
//   frame=qt   use Qt's own Qt::ExpandedClientAreaHint instead of the ported frame; with check, only reports
//   titlefade  fade a framed window's DWM title bar colours with its content (title_bar_fade.cpp), then quit
//   resizegap  measure how much of the window shows black right after each step of a resize, then quit
//              (compare runs with QT_D3D_NO_FLIP=1, QSG_RENDER_LOOP=basic or QSG_RHI_BACKEND=opengl|d3d12|vulkan)
// With no option the window stays open for trying it by hand: dragging, resizing, snapping, the taskbar buttons.

#include "frame_checks.h"
#include "native_frame.h"
#include "taskbar_buttons.h"
#include "title_bar_fade.h"

#include <QDir>
#include <QGuiApplication>
#include <QQmlContext>
#include <QQuickView>
#include <QTimer>

namespace {
constexpr int kFixedArguments = 2;  // the program name and the output folder
constexpr int kWindowWidth = 900;
constexpr int kWindowHeight = 560;
constexpr int kMinimumWidth = 480;
constexpr int kMinimumHeight = 320;
}

int main(int argc, char *argv[])
{
	QGuiApplication app(argc, argv);
	const QStringList arguments = app.arguments();
	if (arguments.size() < kFixedArguments) {
		qCritical("usage: windows_test <output folder> [check] [frame=qt] [resizegap] [titlefade]");
		return 2;
	}
	QDir outputFolder(arguments.at(1));
	outputFolder.mkpath(QStringLiteral("."));
	const QStringList options = arguments.mid(kFixedArguments);
	const bool checking = options.contains(QStringLiteral("check"));
	const bool qtHints = options.contains(QStringLiteral("frame=qt"));
	const bool resizeGap = options.contains(QStringLiteral("resizegap"));
	if (options.contains(QStringLiteral("titlefade")))
		return TitleBarFade(outputFolder).run();

	QQuickView view;
	view.setTitle(QStringLiteral("Album Drive - Windows frame test"));
	view.setResizeMode(QQuickView::SizeRootObjectToView);
	view.resize(kWindowWidth, kWindowHeight);
	view.setMinimumSize(QSize(kMinimumWidth, kMinimumHeight));

	NativeFrame *frame = nullptr;
	if (qtHints)
		view.setFlags(view.flags() | Qt::ExpandedClientAreaHint | Qt::NoTitleBarBackgroundHint);
	else
		frame = new NativeFrame(&view, &view);
	auto *taskbar = new TaskbarButtons(&view, &view);
	view.rootContext()->setContextProperty(QStringLiteral("nativeFrame"), frame);
	view.rootContext()->setContextProperty(QStringLiteral("taskbar"), taskbar);
	// Shown in the title bar, so runs with different renderers can be told apart by eye.
	const bool oldSwapChain = qEnvironmentVariableIntValue("QT_D3D_NO_FLIP") != 0;
	const QString rendererName = qEnvironmentVariable("QSG_RHI_BACKEND", QStringLiteral("d3d11"))
		+ (oldSwapChain ? QStringLiteral(", old swap chain") : QString());
	view.rootContext()->setContextProperty(QStringLiteral("rendererName"), rendererName);
	view.loadFromModule("WindowsTest", "Main");
	if (view.status() == QQuickView::Error)
		return 1;
	view.show();
	if (frame)
		frame->prepare();

	if (!checking && !resizeGap)
		return app.exec();

	int failures = 0;
	QTimer::singleShot(0, &view, [&]() {
		FrameChecks checks(&view, frame, taskbar, outputFolder);
		if (resizeGap)
			checks.measureResizeGap();
		else if (qtHints)
			checks.reportQtHints();
		else
			failures = checks.run();
		checks.writeLog();
		app.quit();
	});
	app.exec();
	return failures;
}
