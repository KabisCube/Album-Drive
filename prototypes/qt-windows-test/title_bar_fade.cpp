// Two measurements on a framed window (Qt::Dialog, like the app's settings and recap windows):
// 1. Stepped: one fade step per presented frame. After each step the screen is read at the middle of the caption
//    and of the content. The caption's colour is matched against the fade's steps to see how many frames it lags.
// 2. Free-running: a 2 s fade at the display's rate, one step per frame from afterAnimating, with and without the DWM colour calls,
//    counting frames that took longer than 1.5 refresh intervals and timing the calls.

#include "title_bar_fade.h"

#include <QColor>
#include <QCoreApplication>
#include <QElapsedTimer>
#include <QEventLoop>
#include <QFile>
#include <QQuickView>
#include <QScreen>
#include <QThread>
#include <QTimer>

#include <dwmapi.h>
#include <windows.h>

#include <algorithm>
#include <cmath>

namespace {
// Theme colours: the test frame's dark theme and a light one
const QColor kDarkBackground(0x2e, 0x24, 0x26);
const QColor kDarkText(0xf2, 0xe8, 0xdc);
const QColor kLightBackground(0xef, 0xe6, 0xd8);
const QColor kLightText(0x2b, 0x22, 0x24);

// DWM attributes (Windows 11, build 22000 and later)
constexpr DWORD kBorderColorAttribute = 34;
constexpr DWORD kCaptionColorAttribute = 35;
constexpr DWORD kTextColorAttribute = 36;
constexpr DWORD kFirstCustomColorBuild = 22000;

// Window
constexpr int kWindowWidth = 640;
constexpr int kWindowHeight = 360;
constexpr qreal kCaptionSampleX = 0.55;  // past the left-aligned title text, before the caption buttons

// Timing
constexpr int kFadeMs = 2000;            // the app's default theme_fade_seconds
constexpr int kSteppedSteps = 120;
constexpr int kPollMs = 1;
constexpr int kFrameTimeoutMs = 200;
constexpr int kSettleMs = 500;
constexpr double kMissedFrameFactor = 1.5;
constexpr int kMaxLagReported = 5;
constexpr int kMatchTolerance = 3;       // per channel, 0-255
constexpr double kPercent = 100;
constexpr double kMicrosecondsPerNanosecond = 0.001;

QColor mixed(const QColor &from, const QColor &to, double share)
{
	return QColor::fromRgbF(float(from.redF() + (to.redF() - from.redF()) * share),
		float(from.greenF() + (to.greenF() - from.greenF()) * share),
		float(from.blueF() + (to.blueF() - from.blueF()) * share));
}

COLORREF colorRef(const QColor &color)
{
	return RGB(color.red(), color.green(), color.blue());
}

void setColorAttribute(HWND window, DWORD attribute, const QColor &color)
{
	const COLORREF value = colorRef(color);
	DwmSetWindowAttribute(window, attribute, &value, sizeof(value));
}

void applyTitleBarColors(HWND window, const QColor &background, const QColor &text)
{
	setColorAttribute(window, kCaptionColorAttribute, background);
	setColorAttribute(window, kBorderColorAttribute, background);
	setColorAttribute(window, kTextColorAttribute, text);
}

int colorDistance(COLORREF screen, const QColor &color)
{
	return std::max({std::abs(int(GetRValue(screen)) - color.red()), std::abs(int(GetGValue(screen)) - color.green()),
		std::abs(int(GetBValue(screen)) - color.blue())});
}

DWORD windowsBuild()
{
	using RtlGetVersionFunction = LONG(WINAPI *)(OSVERSIONINFOW *);
	OSVERSIONINFOW version{};
	version.dwOSVersionInfoSize = sizeof(version);
	const auto getVersion = reinterpret_cast<RtlGetVersionFunction>(
		reinterpret_cast<void *>(GetProcAddress(GetModuleHandleW(L"ntdll.dll"), "RtlGetVersion")));
	if (getVersion)
		getVersion(&version);
	return version.dwBuildNumber;
}

void pause(int milliseconds)
{
	QElapsedTimer timer;
	timer.start();
	while (timer.elapsed() < milliseconds) {
		QCoreApplication::processEvents();
		QThread::msleep(kPollMs);
	}
}
}

TitleBarFade::TitleBarFade(const QDir &outputFolder)
	: m_outputFolder(outputFolder)
{
}

void TitleBarFade::line(const QString &text)
{
	m_lines.append(text);
	qInfo("%s", qPrintable(text));
}

int TitleBarFade::run()
{
	const DWORD build = windowsBuild();
	line(QStringLiteral("Windows build %1").arg(build));
	if (build < kFirstCustomColorBuild) {
		line(QStringLiteral("custom caption colours need build %1; only the dark mode switch is available").arg(kFirstCustomColorBuild));
		return 1;
	}

	QQuickView view;
	view.setFlags(Qt::Dialog);
	view.setTitle(QStringLiteral("Album Drive - title bar fade test"));
	view.resize(kWindowWidth, kWindowHeight);
	view.setColor(kDarkBackground);
	int framesSwapped = 0;
	QElapsedTimer frameClock;
	QList<qint64> frameTimes;
	QObject::connect(&view, &QQuickWindow::frameSwapped, &view, [&]() {
		++framesSwapped;
		frameTimes.append(frameClock.nsecsElapsed());
	}, Qt::DirectConnection);
	view.show();
	const HWND window = reinterpret_cast<HWND>(view.winId());
	SetWindowPos(window, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE);
	applyTitleBarColors(window, kDarkBackground, kDarkText);
	pause(kSettleMs);

	auto waitForFrame = [&]() {
		const int target = framesSwapped + 1;
		QElapsedTimer timer;
		timer.start();
		while (framesSwapped < target && timer.elapsed() < kFrameTimeoutMs) {
			QCoreApplication::processEvents();
			QThread::msleep(kPollMs);
		}
	};

	RECT windowRect{};
	DwmGetWindowAttribute(window, DWMWA_EXTENDED_FRAME_BOUNDS, &windowRect, sizeof(windowRect));
	RECT clientRect{};
	GetClientRect(window, &clientRect);
	POINT clientMiddle{clientRect.right / 2, clientRect.bottom / 2};
	ClientToScreen(window, &clientMiddle);
	POINT clientTop{0, 0};
	ClientToScreen(window, &clientTop);
	const POINT captionPoint{windowRect.left + LONG((windowRect.right - windowRect.left) * kCaptionSampleX),
		(windowRect.top + clientTop.y) / 2};
	HDC screen = GetDC(nullptr);

	// 1. Stepped
	QList<QColor> steps;
	for (int step = 0; step <= kSteppedSteps; ++step)
		steps.append(mixed(kDarkBackground, kLightBackground, double(step) / kSteppedSteps));
	QList<int> lagCounts(kMaxLagReported + 2, 0);
	int contentMismatches = 0;
	int captionUnmatched = 0;
	for (int step = 1; step <= kSteppedSteps; ++step) {
		const double share = double(step) / kSteppedSteps;
		view.setColor(steps[step]);
		applyTitleBarColors(window, steps[step], mixed(kDarkText, kLightText, share));
		waitForFrame();
		DwmFlush();
		const COLORREF caption = GetPixel(screen, captionPoint.x, captionPoint.y);
		const COLORREF content = GetPixel(screen, clientMiddle.x, clientMiddle.y);
		if (colorDistance(content, steps[step]) > kMatchTolerance)
			++contentMismatches;
		int bestStep = -1;
		int bestDistance = kMatchTolerance + 1;
		for (int candidate = 0; candidate <= step; ++candidate) {
			const int distance = colorDistance(caption, steps[candidate]);
			if (distance < bestDistance) {
				bestDistance = distance;
				bestStep = candidate;
			}
		}
		if (bestStep < 0)
			++captionUnmatched;
		else
			++lagCounts[std::min(step - bestStep, kMaxLagReported + 1)];
	}
	QStringList lagText;
	for (int lag = 0; lag < lagCounts.size(); ++lag) {
		if (lagCounts[lag])
			lagText.append(QStringLiteral("%1%2 frames: %3").arg(lag).arg(lag > kMaxLagReported ? QStringLiteral("+") : QString()).arg(lagCounts[lag]));
	}
	line(QStringLiteral("stepped fade, %1 steps: content not matching its step %2; caption lag behind the content: %3; "
		"caption matching no step %4").arg(kSteppedSteps).arg(contentMismatches).arg(lagText.join(QStringLiteral(", ")))
		.arg(captionUnmatched));
	ReleaseDC(nullptr, screen);

	// 2. Free-running, as the app does it
	const double refreshInterval = 1e9 / view.screen()->refreshRate();
	for (const bool withTitleBar : {false, true, false, true}) {
		view.setColor(kDarkBackground);
		applyTitleBarColors(window, kDarkBackground, kDarkText);
		pause(kSettleMs);
		frameTimes.clear();
		qint64 callNanoseconds = 0;
		int calls = 0;
		QElapsedTimer fade;
		auto step = [&]() {
			const double share = std::min(1.0, double(fade.elapsed()) / kFadeMs);
			view.setColor(mixed(kDarkBackground, kLightBackground, share));
			if (withTitleBar) {
				QElapsedTimer call;
				call.start();
				applyTitleBarColors(window, mixed(kDarkBackground, kLightBackground, share), mixed(kDarkText, kLightText, share));
				callNanoseconds += call.nsecsElapsed();
				++calls;
			}
			view.update();
		};
		const QMetaObject::Connection perFrame = QObject::connect(&view, &QQuickWindow::afterAnimating, &view, step);
		QEventLoop loop;
		QTimer::singleShot(kFadeMs, &loop, &QEventLoop::quit);
		frameClock.start();
		fade.start();
		step();
		loop.exec();
		QObject::disconnect(perFrame);
		int missed = 0;
		for (int index = 1; index < frameTimes.size(); ++index) {
			if (frameTimes[index] - frameTimes[index - 1] > refreshInterval * kMissedFrameFactor)
				++missed;
		}
		const int intervals = std::max(1, int(frameTimes.size()) - 1);
		line(QStringLiteral("free fade %1: %2 frames at %3 Hz, missed %4%%5").arg(withTitleBar ? QStringLiteral("with title bar colours")
			: QStringLiteral("content only")).arg(frameTimes.size()).arg(view.screen()->refreshRate(), 0, 'f', 0)
			.arg(missed * kPercent / intervals, 0, 'f', 1)
			.arg(withTitleBar ? QStringLiteral(", DWM calls %1 us per frame").arg(callNanoseconds * kMicrosecondsPerNanosecond / std::max(1, calls), 0, 'f', 0) : QString()));
	}

	QFile file(m_outputFolder.filePath(QStringLiteral("title-bar-fade.txt")));
	if (file.open(QIODevice::WriteOnly | QIODevice::Truncate))
		file.write(m_lines.join(QLatin1Char('\n')).toUtf8() + '\n');
	return 0;
}
