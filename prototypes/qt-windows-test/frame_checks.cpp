#include "frame_checks.h"

#include "native_frame.h"
#include "taskbar_buttons.h"
#include "window_identity.h"

#include <QCoreApplication>
#include <QElapsedTimer>
#include <QFile>
#include <QQuickItem>
#include <QTextStream>

#include <dwmapi.h>

#include <algorithm>
#include <cmath>

namespace {
// Waiting
constexpr int kPollMs = 5;
constexpr int kSettleFrames = 2;
constexpr int kSettleTimeoutMs = 300;
constexpr int kStateTimeoutMs = 3000;
constexpr int kTaskbarTimeoutMs = 8000;
constexpr int kClickTimeoutMs = 500;     // a click on a disabled button changes nothing, so this one runs out

// Picture comparison: the screen against Qt Quick's own rendering of the same window
constexpr int kBorderInset = 2;          // Windows 11 draws a 1 px outline around the window
constexpr int kCornerSkip = 12;          // the rounded corners show what is behind the window
constexpr double kMeanTolerance = 1.0;   // per channel, 0-255
constexpr int kTopBandTolerance = 24;    // largest difference allowed in the title bar rows
constexpr int kTopBandHeight = 40;       // logical px checked as "the title bar rows"

// Geometry
constexpr int kResizeGrowth = 120;       // physical px added to each side length by the resize check
constexpr int kEdgeInset = 1;            // physical px in from the window's outer edge for the edge hit tests
constexpr const char *kTestAppId = "AlbumDrive.WindowsTest";  // not the app's own id, so it never groups with it

// Resize gap measurement
constexpr int kResizeGapSteps = 30;      // per direction (growing, then shrinking) and edge
constexpr int kResizeGapStepPx = 12;     // physical px per step, about one mouse move during a quick drag
constexpr int kResizeGapStepMs = 16;     // longest wait for a frame between steps
constexpr int kBlackLevel = 10;          // a pixel this dark in every channel counts as black (the theme's darkest is 28)
constexpr double kBlackStepShare = 0.001;  // a step counts as showing black above this share of the window
constexpr double kPercent = 100;

QImage captureScreenRect(const RECT &rect)
{
	const int width = rect.right - rect.left;
	const int height = rect.bottom - rect.top;
	HDC screen = GetDC(nullptr);
	HDC memory = CreateCompatibleDC(screen);
	BITMAPINFO info{};
	info.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
	info.bmiHeader.biWidth = width;
	info.bmiHeader.biHeight = -height;
	info.bmiHeader.biPlanes = 1;
	info.bmiHeader.biBitCount = 32;
	info.bmiHeader.biCompression = BI_RGB;
	void *bits = nullptr;
	HBITMAP bitmap = CreateDIBSection(memory, &info, DIB_RGB_COLORS, &bits, nullptr, 0);
	HGDIOBJ previous = SelectObject(memory, bitmap);
	BitBlt(memory, 0, 0, width, height, screen, rect.left, rect.top, SRCCOPY | CAPTUREBLT);
	const QImage image = QImage(static_cast<const uchar *>(bits), width, height, QImage::Format_RGB32).copy();
	SelectObject(memory, previous);
	DeleteObject(bitmap);
	DeleteDC(memory);
	ReleaseDC(nullptr, screen);
	return image;
}

int channelDifference(QRgb first, QRgb second)
{
	return std::max({std::abs(qRed(first) - qRed(second)), std::abs(qGreen(first) - qGreen(second)),
		std::abs(qBlue(first) - qBlue(second))});
}

QString rectText(const RECT &rect)
{
	return QStringLiteral("(%1, %2)-(%3, %4)").arg(rect.left).arg(rect.top).arg(rect.right).arg(rect.bottom);
}

bool sameRect(const RECT &first, const RECT &second)
{
	return first.left == second.left && first.top == second.top && first.right == second.right && first.bottom == second.bottom;
}

QString hresultText(HRESULT result)
{
	return QStringLiteral("0x%1").arg(quint32(result), 8, 16, QLatin1Char('0'));
}

// At a fractional scale a whole number of physical pixels is rarely a whole number of logical ones, so QML's size
// rounds back to one pixel either side.
bool sizesMatch(const QSize &scene, const QSize &client, qreal ratio)
{
	const int tolerance = ratio == std::floor(ratio) ? 0 : 1;
	return std::abs(scene.width() - client.width()) <= tolerance && std::abs(scene.height() - client.height()) <= tolerance;
}
}

FrameChecks::FrameChecks(QQuickView *view, NativeFrame *frame, TaskbarButtons *taskbar, const QDir &outputFolder)
	: m_view(view), m_frame(frame), m_taskbar(taskbar), m_outputFolder(outputFolder)
{
	QObject::connect(view, &QQuickWindow::frameSwapped, view, [this]() { ++m_framesSwapped; });
	QObject::connect(taskbar, &TaskbarButtons::changed, view, [this]() { ++m_taskbarChanges; });
}

void FrameChecks::line(const QString &text)
{
	m_lines.append(text);
	QTextStream(stdout) << text << Qt::endl;
}

void FrameChecks::check(const QString &name, bool passed, const QString &detail)
{
	if (!passed)
		++m_failures;
	line(QStringLiteral("%1 %2%3").arg(passed ? QStringLiteral("PASS") : QStringLiteral("FAIL"), name,
		detail.isEmpty() ? QString() : QStringLiteral(": ") + detail));
}

bool FrameChecks::waitUntil(const std::function<bool()> &condition, int timeoutMs)
{
	QElapsedTimer timer;
	timer.start();
	while (!condition()) {
		if (timer.elapsed() > timeoutMs)
			return false;
		QCoreApplication::processEvents(QEventLoop::AllEvents, kPollMs);
		Sleep(kPollMs);
	}
	return true;
}

void FrameChecks::settle()
{
	m_view->update();
	const int target = m_framesSwapped + kSettleFrames;
	waitUntil([&]() { return m_framesSwapped >= target; }, kSettleTimeoutMs);
}

HWND FrameChecks::handle() const
{
	return reinterpret_cast<HWND>(m_view->winId());
}

RECT FrameChecks::windowRect() const
{
	RECT rect{};
	GetWindowRect(handle(), &rect);
	return rect;
}

RECT FrameChecks::clientRectOnScreen() const
{
	RECT rect{};
	GetClientRect(handle(), &rect);
	POINT topLeft{rect.left, rect.top};
	POINT bottomRight{rect.right, rect.bottom};
	ClientToScreen(handle(), &topLeft);
	ClientToScreen(handle(), &bottomRight);
	return {topLeft.x, topLeft.y, bottomRight.x, bottomRight.y};
}

POINT FrameChecks::screenPointOf(const QString &itemName, qreal xShare, qreal yShare) const
{
	const auto *item = m_view->rootObject()->findChild<QQuickItem *>(itemName);
	const QPointF scenePoint = item->mapToScene(QPointF(item->width() * xShare, item->height() * yShare));
	const qreal ratio = m_view->devicePixelRatio();
	POINT point{LONG(std::floor(scenePoint.x() * ratio)), LONG(std::floor(scenePoint.y() * ratio))};
	ClientToScreen(handle(), &point);
	return point;
}

LRESULT FrameChecks::hitTestAt(POINT screenPoint) const
{
	return SendMessageW(handle(), WM_NCHITTEST, 0, MAKELPARAM(screenPoint.x, screenPoint.y));
}

QString FrameChecks::hitName(LRESULT hit) const
{
	switch (hit) {
	case HTCLIENT: return QStringLiteral("client");
	case HTCAPTION: return QStringLiteral("caption");
	case HTLEFT: return QStringLiteral("left");
	case HTRIGHT: return QStringLiteral("right");
	case HTTOP: return QStringLiteral("top");
	case HTBOTTOM: return QStringLiteral("bottom");
	case HTTOPLEFT: return QStringLiteral("top-left");
	case HTTOPRIGHT: return QStringLiteral("top-right");
	case HTBOTTOMLEFT: return QStringLiteral("bottom-left");
	case HTBOTTOMRIGHT: return QStringLiteral("bottom-right");
	case HTNOWHERE: return QStringLiteral("nowhere");
	default: return QString::number(hit);
	}
}

void FrameChecks::checkHit(const QString &name, POINT screenPoint, LRESULT expected)
{
	const LRESULT hit = hitTestAt(screenPoint);
	check(QStringLiteral("hit test %1").arg(name), hit == expected,
		QStringLiteral("at (%1, %2) got %3, expected %4").arg(screenPoint.x).arg(screenPoint.y).arg(hitName(hit), hitName(expected)));
}

QImage FrameChecks::screenCapture() const
{
	// The window is put on top for the capture, so nothing else on the desktop is in the picture.
	SetWindowPos(handle(), HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
	const_cast<FrameChecks *>(this)->settle();
	DwmFlush();
	const QImage image = captureScreenRect(windowRect());
	SetWindowPos(handle(), HWND_NOTOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
	return image;
}

void FrameChecks::checkStyle(const QString &when)
{
	const LONG_PTR style = GetWindowLongPtrW(handle(), GWL_STYLE);
	check(QStringLiteral("%1: WS_CAPTION kept (snapping, maximize animation)").arg(when), (style & WS_CAPTION) == WS_CAPTION);
	check(QStringLiteral("%1: WS_THICKFRAME (side snapping, Win+Left/Right, dragging out of maximized)").arg(when),
		(style & WS_THICKFRAME) == WS_THICKFRAME);
	constexpr LONG_PTR kSnapStyles = WS_SYSMENU | WS_MINIMIZEBOX | WS_MAXIMIZEBOX;
	check(QStringLiteral("%1: system menu and minimize/maximize styles, as the app's window has (snapping, Win+arrow)").arg(when),
		(style & kSnapStyles) == kSnapStyles);
	const RECT window = windowRect();
	const RECT client = clientRectOnScreen();
	check(QStringLiteral("%1: no system frame or caption (client area = window)").arg(when), sameRect(window, client),
		QStringLiteral("window %1, client %2").arg(rectText(window), rectText(client)));
	const qreal ratio = m_view->devicePixelRatio();
	const QSize scene(qRound(m_view->rootObject()->width() * ratio), qRound(m_view->rootObject()->height() * ratio));
	const QSize clientSize(client.right - client.left, client.bottom - client.top);
	check(QStringLiteral("%1: QML fills the client area").arg(when), sizesMatch(scene, clientSize, ratio),
		QStringLiteral("scene %1x%2 px, client %3x%4 px").arg(scene.width()).arg(scene.height()).arg(clientSize.width()).arg(clientSize.height()));
}

void FrameChecks::checkPicture()
{
	const QImage screen = screenCapture();
	const QImage rendered = m_view->grabWindow().convertToFormat(QImage::Format_RGB32);
	screen.save(m_outputFolder.filePath(QStringLiteral("screen.png")));
	rendered.save(m_outputFolder.filePath(QStringLiteral("rendered.png")));
	if (screen.size() != rendered.size()) {
		check(QStringLiteral("screen matches Qt Quick's rendering"), false,
			QStringLiteral("screen %1x%2, rendered %3x%4").arg(screen.width()).arg(screen.height()).arg(rendered.width()).arg(rendered.height()));
		return;
	}
	const qreal ratio = m_view->devicePixelRatio();
	const int corner = qRound(kCornerSkip * ratio);
	const int topBand = qRound(kTopBandHeight * ratio);
	QImage difference(screen.size(), QImage::Format_RGB32);
	double total = 0;
	qint64 count = 0;
	int topBandWorst = 0;
	for (int y = 0; y < screen.height(); ++y) {
		for (int x = 0; x < screen.width(); ++x) {
			const int amount = channelDifference(screen.pixel(x, y), rendered.pixel(x, y));
			difference.setPixel(x, y, qRgb(amount, amount, amount));
			const bool nearEdge = x < kBorderInset || y < kBorderInset || x >= screen.width() - kBorderInset || y >= screen.height() - kBorderInset;
			const bool inCorner = (x < corner || x >= screen.width() - corner) && (y < corner || y >= screen.height() - corner);
			if (nearEdge || inCorner)
				continue;
			total += amount;
			++count;
			if (y < topBand)
				topBandWorst = std::max(topBandWorst, amount);
		}
	}
	difference.save(m_outputFolder.filePath(QStringLiteral("difference.png")));
	const double mean = count ? total / count : 0;
	check(QStringLiteral("screen matches Qt Quick's rendering"), mean <= kMeanTolerance,
		QStringLiteral("mean difference %1 (corners and outline left out)").arg(mean, 0, 'f', 3));
	check(QStringLiteral("no system caption over the title bar"), topBandWorst <= kTopBandTolerance,
		QStringLiteral("largest difference in the top %1 px: %2").arg(topBand).arg(topBandWorst));
	const QRgb cornerPixel = screen.pixel(0, 0);
	const QRgb framePixel = rendered.pixel(0, 0);
	line(QStringLiteral("INFO top-left pixel on screen #%1, rendered #%2 (they differ when Windows rounds the corner)")
		.arg(cornerPixel & RGB_MASK, 6, 16, QLatin1Char('0')).arg(framePixel & RGB_MASK, 6, 16, QLatin1Char('0')));
}

void FrameChecks::checkRestoredHits()
{
	const RECT rect = windowRect();
	const LONG middleX = (rect.left + rect.right) / 2;
	const LONG middleY = (rect.top + rect.bottom) / 2;
	const LONG left = rect.left + kEdgeInset;
	const LONG right = rect.right - 1 - kEdgeInset;
	const LONG top = rect.top + kEdgeInset;
	const LONG bottom = rect.bottom - 1 - kEdgeInset;
	checkHit(QStringLiteral("left edge"), {left, middleY}, HTLEFT);
	checkHit(QStringLiteral("right edge"), {right, middleY}, HTRIGHT);
	checkHit(QStringLiteral("top edge"), {middleX, top}, HTTOP);
	checkHit(QStringLiteral("bottom edge"), {middleX, bottom}, HTBOTTOM);
	checkHit(QStringLiteral("top-left corner"), {left, top}, HTTOPLEFT);
	checkHit(QStringLiteral("top-right corner"), {right, top}, HTTOPRIGHT);
	checkHit(QStringLiteral("bottom-left corner"), {left, bottom}, HTBOTTOMLEFT);
	checkHit(QStringLiteral("bottom-right corner"), {right, bottom}, HTBOTTOMRIGHT);
	checkHit(QStringLiteral("empty title bar"), screenPointOf(QStringLiteral("titleBar"), 0.3), HTCAPTION);
	checkHit(QStringLiteral("title text"), screenPointOf(QStringLiteral("titleText")), HTCAPTION);
	checkHit(QStringLiteral("title bar beside its control"), screenPointOf(QStringLiteral("titleBar"), 0.68), HTCAPTION);
	checkHit(QStringLiteral("control in the title bar"), screenPointOf(QStringLiteral("titleControl")), HTCLIENT);
	checkHit(QStringLiteral("minimize button"), screenPointOf(QStringLiteral("minimizeButton")), HTCLIENT);
	checkHit(QStringLiteral("maximize button"), screenPointOf(QStringLiteral("maximizeButton")), HTCLIENT);
	checkHit(QStringLiteral("close button"), screenPointOf(QStringLiteral("closeButton")), HTCLIENT);
	checkHit(QStringLiteral("content"), screenPointOf(QStringLiteral("content")), HTCLIENT);
}

void FrameChecks::checkResize()
{
	const RECT before = windowRect();
	const int width = before.right - before.left + kResizeGrowth;
	const int height = before.bottom - before.top + kResizeGrowth;
	SetWindowPos(handle(), nullptr, 0, 0, width, height, SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE);
	const qreal ratio = m_view->devicePixelRatio();
	const bool resized = waitUntil([&]() { return qRound(m_view->rootObject()->width() * ratio) == width; }, kStateTimeoutMs);
	settle();
	check(QStringLiteral("resized: QML follows"), resized);
	checkStyle(QStringLiteral("resized"));
	SetWindowPos(handle(), nullptr, 0, 0, before.right - before.left, before.bottom - before.top, SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE);
	waitUntil([&]() { return sameRect(windowRect(), before); }, kStateTimeoutMs);
	settle();
}

void FrameChecks::checkMaximized()
{
	const RECT before = windowRect();
	MONITORINFO monitor{};
	monitor.cbSize = sizeof(monitor);
	GetMonitorInfoW(MonitorFromWindow(handle(), MONITOR_DEFAULTTONEAREST), &monitor);
	m_view->showMaximized();
	const bool maximized = waitUntil([&]() { return IsZoomed(handle()) && sameRect(clientRectOnScreen(), monitor.rcWork); }, kStateTimeoutMs);
	settle();
	check(QStringLiteral("maximized: client area is exactly the monitor's work area"), maximized,
		QStringLiteral("client %1, work area %2").arg(rectText(clientRectOnScreen()), rectText(monitor.rcWork)));
	const qreal ratio = m_view->devicePixelRatio();
	const RECT client = clientRectOnScreen();
	const QSize scene(qRound(m_view->rootObject()->width() * ratio), qRound(m_view->rootObject()->height() * ratio));
	check(QStringLiteral("maximized: QML fills the client area"), sizesMatch(scene, QSize(client.right - client.left, client.bottom - client.top), ratio),
		QStringLiteral("scene %1x%2 px").arg(scene.width()).arg(scene.height()));
	checkHit(QStringLiteral("maximized: top row is the title bar, not a resize edge"), screenPointOf(QStringLiteral("titleBar"), 0.3, 0), HTCAPTION);
	checkHit(QStringLiteral("maximized: left edge is content, not a resize edge"), {client.left, (client.top + client.bottom) / 2}, HTCLIENT);
	checkHit(QStringLiteral("maximized: maximize button"), screenPointOf(QStringLiteral("maximizeButton")), HTCLIENT);
	m_view->showNormal();
	const bool restored = waitUntil([&]() { return !IsZoomed(handle()) && sameRect(windowRect(), before); }, kStateTimeoutMs);
	settle();
	check(QStringLiteral("restored after maximize: same place and size"), restored,
		QStringLiteral("now %1, before %2").arg(rectText(windowRect()), rectText(before)));
	checkStyle(QStringLiteral("restored after maximize"));
}

void FrameChecks::checkMinimizeRestore()
{
	const RECT before = windowRect();
	m_view->showMinimized();
	const bool minimized = waitUntil([&]() { return IsIconic(handle()) != FALSE; }, kStateTimeoutMs);
	check(QStringLiteral("minimized"), minimized);
	m_view->showNormal();
	const bool restored = waitUntil([&]() { return !IsIconic(handle()) && sameRect(windowRect(), before); }, kStateTimeoutMs);
	settle();
	check(QStringLiteral("restored after minimize: same place and size"), restored,
		QStringLiteral("now %1, before %2").arg(rectText(windowRect()), rectText(before)));
	checkStyle(QStringLiteral("restored after minimize"));
}

void FrameChecks::checkTaskbar()
{
	if (!m_taskbar->failure().isEmpty()) {
		check(QStringLiteral("taskbar interface"), false, m_taskbar->failure());
		return;
	}
	const bool added = waitUntil([&]() { return m_taskbar->added(); }, kTaskbarTimeoutMs);
	check(QStringLiteral("taskbar buttons added after TaskbarButtonCreated"), added,
		QStringLiteral("last result %1").arg(hresultText(m_taskbar->lastResult())));
	if (!added)
		return;
	auto shown = [&]() {
		QStringList parts;
		for (int index = 0; index < m_taskbar->shownNames().size(); ++index)
			parts.append(m_taskbar->shownNames().at(index) + (m_taskbar->shownEnabled().value(index) ? QString() : QStringLiteral(" (disabled)")));
		return parts.join(QStringLiteral(", "));
	};
	QObject *root = m_view->rootObject();
	// Posted, like a real click: Qt runs application-wide native event filters on WM_COMMAND only when it comes
	// through the message queue (qwindowscontext.cpp, isInputMessage), not when it is sent straight to the window.
	auto click = [&](int index) {
		const int changesBefore = m_taskbarChanges;
		PostMessageW(handle(), WM_COMMAND, MAKEWPARAM(TaskbarButtons::buttonId(index), THBN_CLICKED), 0);
		waitUntil([&]() { return m_taskbarChanges > changesBefore; }, kClickTimeoutMs);
	};
	check(QStringLiteral("taskbar shows the first track's state"), shown() == QStringLiteral("previous (disabled), play, next"), shown());
	click(1);
	check(QStringLiteral("taskbar play: player plays, button turns to pause"),
		root->property("playing").toBool() && m_taskbar->shownNames().value(1) == QStringLiteral("pause"), shown());
	click(2);
	check(QStringLiteral("taskbar next: next track, previous enabled"),
		root->property("track").toInt() == 1 && m_taskbar->shownEnabled().value(0), shown());
	click(2);
	click(2);
	check(QStringLiteral("taskbar next on the last track: disabled button does nothing"),
		root->property("track").toInt() == 2 && !m_taskbar->shownEnabled().value(2), shown());
	click(0);
	check(QStringLiteral("taskbar previous"), root->property("track").toInt() == 1, shown());
	const int addsBefore = m_taskbar->addCount();
	SendMessageW(handle(), m_taskbar->createdMessage(), 0, 0);
	QCoreApplication::processEvents();
	check(QStringLiteral("taskbar buttons added again after Explorer restarts (TaskbarButtonCreated again)"),
		m_taskbar->addCount() == addsBefore + 1 && SUCCEEDED(m_taskbar->lastResult()),
		QStringLiteral("adds %1 -> %2, result %3").arg(addsBefore).arg(m_taskbar->addCount()).arg(hresultText(m_taskbar->lastResult())));
	check(QStringLiteral("taskbar keeps the player's state after re-adding"), shown() == QStringLiteral("previous, pause, next"), shown());
}

void FrameChecks::checkIdentity()
{
	const QString appId = QString::fromLatin1(kTestAppId);
	const QString error = setWindowAppId(m_view, appId);
	const QString readBack = windowAppId(m_view);
	check(QStringLiteral("window AppUserModelID set and read back"), error.isEmpty() && readBack == appId,
		error.isEmpty() ? QStringLiteral("read back '%1'").arg(readBack) : error);
}

int FrameChecks::run()
{
	const bool exposed = waitUntil([&]() { return m_view->isExposed() && m_framesSwapped > 0; }, kStateTimeoutMs);
	check(QStringLiteral("window shown"), exposed);
	settle();
	line(QStringLiteral("INFO window %1, device pixel ratio %2, DPI %3")
		.arg(rectText(windowRect())).arg(m_view->devicePixelRatio()).arg(GetDpiForWindow(handle())));
	check(QStringLiteral("rounded corners requested"), m_frame->cornerResult() == S_OK, hresultText(m_frame->cornerResult()));
	checkStyle(QStringLiteral("restored"));
	checkPicture();
	checkRestoredHits();
	checkResize();
	checkMaximized();
	checkMinimizeRestore();
	checkTaskbar();
	checkIdentity();
	line(QStringLiteral("%1 failed").arg(m_failures));
	return m_failures;
}

void FrameChecks::reportQtHints()
{
	waitUntil([&]() { return m_view->isExposed() && m_framesSwapped > 0; }, kStateTimeoutMs);
	settle();
	const RECT window = windowRect();
	const RECT client = clientRectOnScreen();
	const QMargins safe = m_view->safeAreaMargins();
	line(QStringLiteral("INFO Qt hints: window %1, client %2, safe area margins %3 %4 %5 %6 (left top right bottom)")
		.arg(rectText(window), rectText(client)).arg(safe.left()).arg(safe.top()).arg(safe.right()).arg(safe.bottom()));
	const LONG middleY = (window.top + window.bottom) / 2;
	const QList<QPair<QString, POINT>> points{
		{QStringLiteral("left edge"), {window.left + kEdgeInset, middleY}},
		{QStringLiteral("top edge"), {(window.left + window.right) / 2, window.top + kEdgeInset}},
		{QStringLiteral("empty title bar"), screenPointOf(QStringLiteral("titleBar"), 0.3)},
		{QStringLiteral("control in the title bar"), screenPointOf(QStringLiteral("titleControl"))},
		{QStringLiteral("close button"), screenPointOf(QStringLiteral("closeButton"))},
		{QStringLiteral("content"), screenPointOf(QStringLiteral("content"))},
	};
	for (const auto &point : points)
		line(QStringLiteral("INFO Qt hints: hit test %1 -> %2").arg(point.first, hitName(hitTestAt(point.second))));
	screenCapture().save(m_outputFolder.filePath(QStringLiteral("screen-qt-hints.png")));
}

void FrameChecks::measureResizeGap()
{
	waitUntil([&]() { return m_view->isExposed() && m_framesSwapped > 0; }, kStateTimeoutMs);
	settle();
	SetWindowPos(handle(), HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
	const RECT start = windowRect();
	for (const bool fromLeft : {false, true}) {
		double totalShare = 0;
		double worstShare = 0;
		int stepsWithBlack = 0;
		int steps = 0;
		for (const int direction : {1, -1}) {
			for (int step = 0; step < kResizeGapSteps; ++step) {
				RECT rect = windowRect();
				const int change = direction * kResizeGapStepPx;
				if (fromLeft)
					rect.left -= change;
				else
					rect.right += change;
				// Like the system's sizing loop: the window gets its new size, then the desktop is composed.
				SetWindowPos(handle(), nullptr, rect.left, rect.top, rect.right - rect.left, rect.bottom - rect.top,
					SWP_NOZORDER | SWP_NOACTIVATE);
				DwmFlush();
				const QImage screen = captureScreenRect(windowRect());
				qint64 black = 0;
				for (int y = 0; y < screen.height(); ++y) {
					const auto *line = reinterpret_cast<const QRgb *>(screen.constScanLine(y));
					for (int x = 0; x < screen.width(); ++x)
						if (std::max({qRed(line[x]), qGreen(line[x]), qBlue(line[x])}) <= kBlackLevel)
							++black;
				}
				const double share = double(black) / (qint64(screen.width()) * screen.height());
				totalShare += share;
				worstShare = std::max(worstShare, share);
				if (share > kBlackStepShare)
					++stepsWithBlack;
				++steps;
				// The time a mouse move takes to come round again during a drag.
				const int target = m_framesSwapped + 1;
				waitUntil([&]() { return m_framesSwapped >= target; }, kResizeGapStepMs);
			}
		}
		line(QStringLiteral("resize gap, dragging the %1 edge: %2 steps, black %3% of the window on average, %4% worst, "
			"black in %5 steps").arg(fromLeft ? QStringLiteral("left") : QStringLiteral("right")).arg(steps)
			.arg(totalShare / steps * kPercent, 0, 'f', 2).arg(worstShare * kPercent, 0, 'f', 2).arg(stepsWithBlack));
		SetWindowPos(handle(), nullptr, start.left, start.top, start.right - start.left, start.bottom - start.top,
			SWP_NOZORDER | SWP_NOACTIVATE);
		settle();
	}
	SetWindowPos(handle(), HWND_NOTOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
}

void FrameChecks::writeLog()
{
	QFile file(m_outputFolder.filePath(QStringLiteral("log.txt")));
	if (file.open(QIODevice::WriteOnly | QIODevice::Truncate))
		file.write(m_lines.join(QLatin1Char('\n')).toUtf8() + '\n');
}
