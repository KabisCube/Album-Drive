#include "native_frame.h"

#include <QGuiApplication>

#include <dwmapi.h>
#include <windowsx.h>

namespace {
// Messages from the queue reach native event filters with no result to fill in (qeventdispatcher_win.cpp).
void setResult(qintptr *result, LRESULT value)
{
	if (result)
		*result = value;
}

constexpr DWORD kFrameRefreshFlags = SWP_FRAMECHANGED | SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE;
// Windows 11's DWMWA_WINDOW_CORNER_PREFERENCE and DWMWCP_ROUND, as plain values so older SDK headers also build.
constexpr DWORD kCornerPreferenceAttribute = 33;
constexpr int kRoundCorners = 2;

LRESULT edgeResult(bool top, bool bottom, bool left, bool right)
{
	if (top && left)
		return HTTOPLEFT;
	if (top && right)
		return HTTOPRIGHT;
	if (bottom && left)
		return HTBOTTOMLEFT;
	if (bottom && right)
		return HTBOTTOMRIGHT;
	if (top)
		return HTTOP;
	if (bottom)
		return HTBOTTOM;
	if (left)
		return HTLEFT;
	if (right)
		return HTRIGHT;
	return HTNOWHERE;
}

LPCWSTR edgeCursor(LRESULT hit)
{
	switch (hit) {
	case HTLEFT:
	case HTRIGHT:
		return IDC_SIZEWE;
	case HTTOP:
	case HTBOTTOM:
		return IDC_SIZENS;
	case HTTOPLEFT:
	case HTBOTTOMRIGHT:
		return IDC_SIZENWSE;
	case HTTOPRIGHT:
	case HTBOTTOMLEFT:
		return IDC_SIZENESW;
	default:
		return nullptr;
	}
}
}

NativeFrame::NativeFrame(QQuickWindow *window, QObject *parent) : QObject(parent), m_window(window)
{
	// A frameless window is a plain popup to Qt; the system menu and minimize/maximize hints give it the styles
	// (WS_SYSMENU, WS_MINIMIZEBOX, WS_MAXIMIZEBOX) that Windows wants before it snaps a window or obeys Win+arrow.
	// A QWidget window, like the app's, has these hints already; a QQuickView starts with Qt::Window alone.
	window->setFlags(window->flags() | Qt::FramelessWindowHint | Qt::WindowSystemMenuHint | Qt::WindowMinMaxButtonsHint
		| Qt::WindowCloseButtonHint);
	QGuiApplication::instance()->installNativeEventFilter(this);
}

NativeFrame::~NativeFrame()
{
	QGuiApplication::instance()->removeNativeEventFilter(this);
}

void NativeFrame::setTitleBar(QQuickItem *item)
{
	if (item == m_titleBar)
		return;
	m_titleBar = item;
	emit titleBarChanged();
}

void NativeFrame::prepare()
{
	m_handle = reinterpret_cast<HWND>(m_window->winId());
	// WS_THICKFRAME makes the window resizable to Windows, which then snaps it to the sides (dragging, Win+Left/Right)
	// and lets a drag on the title bar pull it out of maximized. window_frame.py adds only WS_CAPTION. Neither draws
	// anything: WM_NCCALCSIZE leaves the whole window as client area.
	const LONG_PTR style = GetWindowLongPtrW(m_handle, GWL_STYLE);
	constexpr LONG_PTR kResizableStyles = WS_CAPTION | WS_THICKFRAME;
	if (resizable() && (style & kResizableStyles) != kResizableStyles) {
		SetWindowLongPtrW(m_handle, GWL_STYLE, style | kResizableStyles);
		SetWindowPos(m_handle, nullptr, 0, 0, 0, 0, kFrameRefreshFlags);
	}
	const int corners = kRoundCorners;
	m_cornerResult = DwmSetWindowAttribute(m_handle, kCornerPreferenceAttribute, &corners, sizeof(corners));
}

int NativeFrame::frameThickness() const
{
	const UINT dpi = GetDpiForWindow(m_handle);
	return GetSystemMetricsForDpi(SM_CXFRAME, dpi) + GetSystemMetricsForDpi(SM_CXPADDEDBORDER, dpi);
}

bool NativeFrame::resizable() const
{
	return m_window->minimumSize() != m_window->maximumSize();
}

bool NativeFrame::controlAt(const QPointF &scenePoint) const
{
	QQuickItem *item = m_titleBar;
	QPointF point = item->mapFromScene(scenePoint);
	QQuickItem *child = item->childAt(point.x(), point.y());
	while (child) {
		point = item->mapToItem(child, point);
		// Text takes the left button too (for links), but plain text in the bar is part of the drag area, like the
		// app's title label.
		if (child->acceptedMouseButtons() != Qt::NoButton && !child->inherits("QQuickText"))
			return true;
		item = child;
		child = item->childAt(point.x(), point.y());
	}
	return false;
}

LRESULT NativeFrame::hitTest(int screenX, int screenY) const
{
	POINT point{screenX, screenY};
	ScreenToClient(m_handle, &point);
	const qreal ratio = m_window->devicePixelRatio();
	if (resizable() && !IsZoomed(m_handle)) {
		const int border = frameThickness();
		const int width = qRound(m_window->width() * ratio);
		const int height = qRound(m_window->height() * ratio);
		const LRESULT edge = edgeResult(point.y < border, point.y >= height - border, point.x < border, point.x >= width - border);
		if (edge != HTNOWHERE)
			return edge;
	}
	const QPointF scenePoint(point.x / ratio, point.y / ratio);
	if (m_titleBar && m_titleBar->isVisible()) {
		const QPointF local = m_titleBar->mapFromScene(scenePoint);
		if (m_titleBar->contains(local) && !controlAt(scenePoint))
			return HTCAPTION;
	}
	return HTCLIENT;
}

bool NativeFrame::nativeEventFilter(const QByteArray &eventType, void *message, qintptr *result)
{
	if (eventType != "windows_generic_MSG" || !m_handle)
		return false;
	const MSG *msg = static_cast<const MSG *>(message);
	if (msg->hwnd != m_handle)
		return false;
	switch (msg->message) {
	case WM_NCCALCSIZE: {
		if (!msg->wParam)
			return false;
		// The whole window is client area. Maximized, the client area is kept to the monitor's work area: Windows
		// alone would place the frame off screen, and Qt already fits frameless windows to the work area, so a
		// fixed inset by the frame's thickness (window_frame.py) leaves a gap on every side here.
		if (IsZoomed(m_handle)) {
			auto *parameters = reinterpret_cast<NCCALCSIZE_PARAMS *>(msg->lParam);
			MONITORINFO monitor{};
			monitor.cbSize = sizeof(monitor);
			if (GetMonitorInfoW(MonitorFromRect(&parameters->rgrc[0], MONITOR_DEFAULTTONEAREST), &monitor))
				IntersectRect(&parameters->rgrc[0], &parameters->rgrc[0], &monitor.rcWork);
		}
		setResult(result, 0);
		return true;
	}
	case WM_NCHITTEST:
		setResult(result, hitTest(GET_X_LPARAM(msg->lParam), GET_Y_LPARAM(msg->lParam)));
		return true;
	case WM_SETCURSOR: {
		// Qt keeps its own cursor over the whole window, so the edges show the resize cursors from here.
		const LPCWSTR cursor = edgeCursor(LOWORD(msg->lParam));
		if (!cursor)
			return false;
		SetCursor(LoadCursorW(nullptr, cursor));
		setResult(result, TRUE);
		return true;
	}
	case WM_NCLBUTTONDOWN: {
		// Qt never hands a press on the edges on to Windows, so the resize is started here instead.
		if (msg->wParam < HTLEFT || msg->wParam > HTBOTTOMRIGHT)
			return false;
		ReleaseCapture();
		const WPARAM sizeCommand = SC_SIZE + (msg->wParam - HTLEFT + 1);
		PostMessageW(m_handle, WM_SYSCOMMAND, sizeCommand, msg->lParam);
		setResult(result, 0);
		return true;
	}
	default:
		return false;
	}
}
