#include "taskbar_buttons.h"

#include <QGuiApplication>
#include <QImage>
#include <QPainter>
#include <QPainterPath>

namespace {
// Messages from the queue reach native event filters with no result to fill in (qeventdispatcher_win.cpp).
void setResult(qintptr *result, LRESULT value)
{
	if (result)
		*result = value;
}

// The button icons: white transport symbols, as the app's transport_icon(name, '#ffffff') gives them.
constexpr int kIconSide = 32;
constexpr int kButtonCount = 3;
constexpr UINT kFirstButtonId = 0x6a00;  // windows_taskbar.py's first button id
constexpr qreal kBarWidth = 4;

QPainterPath transportShape(const QString &name)
{
	QPainterPath path;
	const qreal side = kIconSide;
	if (name == QLatin1String("play")) {
		path.moveTo(side * 0.3, side * 0.2);
		path.lineTo(side * 0.8, side * 0.5);
		path.lineTo(side * 0.3, side * 0.8);
	} else if (name == QLatin1String("pause")) {
		path.addRect(side * 0.28, side * 0.2, kBarWidth * 1.5, side * 0.6);
		path.addRect(side * 0.72 - kBarWidth * 1.5, side * 0.2, kBarWidth * 1.5, side * 0.6);
	} else {
		const bool next = name == QLatin1String("next");
		const qreal tip = next ? side * 0.7 : side * 0.3;
		const qreal back = next ? side * 0.25 : side * 0.75;
		path.moveTo(back, side * 0.22);
		path.lineTo(tip, side * 0.5);
		path.lineTo(back, side * 0.78);
		path.addRect(next ? tip : tip - kBarWidth, side * 0.22, kBarWidth, side * 0.56);
	}
	path.closeSubpath();
	return path;
}

HICON makeIcon(const QString &name)
{
	QImage image(kIconSide, kIconSide, QImage::Format_ARGB32_Premultiplied);
	image.fill(Qt::transparent);
	QPainter painter(&image);
	painter.setRenderHint(QPainter::Antialiasing);
	painter.fillPath(transportShape(name), Qt::white);
	painter.end();
	return image.toHICON();
}
}

TaskbarButtons::TaskbarButtons(QWindow *window, QObject *parent) : QObject(parent), m_window(window)
{
	m_createdMessage = RegisterWindowMessageW(L"TaskbarButtonCreated");
	const HRESULT initialized = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
	m_comInitialized = SUCCEEDED(initialized);
	if (FAILED(initialized) && initialized != RPC_E_CHANGED_MODE) {
		m_failure = QStringLiteral("CoInitializeEx 0x%1").arg(quint32(initialized), 8, 16, QLatin1Char('0'));
		return;
	}
	HRESULT result = CoCreateInstance(CLSID_TaskbarList, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&m_taskbar));
	if (SUCCEEDED(result))
		result = m_taskbar->HrInit();
	if (FAILED(result)) {
		m_failure = QStringLiteral("ITaskbarList3 0x%1").arg(quint32(result), 8, 16, QLatin1Char('0'));
		if (m_taskbar)
			m_taskbar->Release();
		m_taskbar = nullptr;
		return;
	}
	for (const char *name : {"previous", "play", "pause", "next"})
		m_icons.insert(QString::fromLatin1(name), makeIcon(QString::fromLatin1(name)));
	QGuiApplication::instance()->installNativeEventFilter(this);
}

TaskbarButtons::~TaskbarButtons()
{
	QGuiApplication::instance()->removeNativeEventFilter(this);
	if (m_taskbar)
		m_taskbar->Release();
	for (HICON icon : std::as_const(m_icons))
		DestroyIcon(icon);
	if (m_comInitialized)
		CoUninitialize();
}

UINT TaskbarButtons::buttonId(int index)
{
	return kFirstButtonId + UINT(index);
}

void TaskbarButtons::update(bool playing, bool previousEnabled, bool playEnabled, bool nextEnabled)
{
	m_wantedNames = {QStringLiteral("previous"), playing ? QStringLiteral("pause") : QStringLiteral("play"), QStringLiteral("next")};
	m_wantedEnabled = {previousEnabled, playEnabled, nextEnabled};
	apply();
}

void TaskbarButtons::apply()
{
	// Before the native window exists there is no taskbar button yet; TaskbarButtonCreated brings the buttons later.
	if (!m_taskbar || !m_window || !m_window->handle())
		return;
	if (m_added && m_wantedNames == m_shownNames && m_wantedEnabled == m_shownEnabled)
		return;
	THUMBBUTTON buttons[kButtonCount] = {};
	for (int index = 0; index < kButtonCount; ++index) {
		THUMBBUTTON &button = buttons[index];
		const QString &name = m_wantedNames.at(index);
		button.dwMask = THB_ICON | THB_TOOLTIP | THB_FLAGS;
		button.iId = buttonId(index);
		button.hIcon = m_icons.value(name);
		const QString tooltip = name.left(1).toUpper() + name.mid(1);
		tooltip.toWCharArray(button.szTip);
		button.dwFlags = m_wantedEnabled.at(index) ? THBF_ENABLED : THBF_DISABLED;
	}
	const HWND handle = reinterpret_cast<HWND>(m_window->winId());
	m_lastResult = m_added ? m_taskbar->ThumbBarUpdateButtons(handle, kButtonCount, buttons)
		: m_taskbar->ThumbBarAddButtons(handle, kButtonCount, buttons);
	if (SUCCEEDED(m_lastResult)) {
		if (!m_added)
			++m_addCount;
		m_added = true;
		m_shownNames = m_wantedNames;
		m_shownEnabled = m_wantedEnabled;
	}
	emit changed();
}

bool TaskbarButtons::nativeEventFilter(const QByteArray &eventType, void *message, qintptr *result)
{
	// winId() would create the native window, and messages arrive while Qt is still creating it.
	if (eventType != "windows_generic_MSG" || !m_window || !m_window->handle())
		return false;
	const MSG *msg = static_cast<const MSG *>(message);
	if (msg->hwnd != reinterpret_cast<HWND>(m_window->winId()))
		return false;
	if (msg->message == m_createdMessage) {
		// A new taskbar button: the first one, or a new one after Explorer restarted while the player stayed open.
		m_added = false;
		m_shownNames.clear();
		m_shownEnabled.clear();
		apply();
		return false;
	}
	if (msg->message == WM_COMMAND && HIWORD(msg->wParam) == THBN_CLICKED) {
		const int index = int(LOWORD(msg->wParam)) - int(kFirstButtonId);
		if (index < 0 || index >= kButtonCount)
			return false;
		if (m_shownEnabled.value(index)) {
			if (index == 0)
				emit previousClicked();
			else if (index == 1)
				emit playClicked();
			else
				emit nextClicked();
		}
		setResult(result, 0);
		return true;
	}
	return false;
}
