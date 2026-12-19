#include "window_place.h"

#include <QGuiApplication>
#include <QScreen>
#include <QWindow>

#include <algorithm>

bool WindowPlace::positioned() const
{
	return !QGuiApplication::platformName().startsWith(QLatin1String("wayland"));
}

QRect WindowPlace::fitted(const QRect &saved) const
{
	QScreen *chosen = nullptr;
	qint64 mostOverlap = 0;
	if (positioned()) {
		for (QScreen *screen : QGuiApplication::screens()) {
			const QRect overlap = screen->availableGeometry().intersected(saved);
			const qint64 area = qint64(overlap.width()) * overlap.height();
			if (!overlap.isEmpty() && area > mostOverlap) {
				mostOverlap = area;
				chosen = screen;
			}
		}
	}
	QScreen *screen = chosen != nullptr ? chosen : QGuiApplication::primaryScreen();
	if (screen == nullptr)
		return saved;
	const QRect available = screen->availableGeometry();
	QRect place(saved.topLeft(), QSize(std::min(saved.width(), available.width()),
		std::min(saved.height(), available.height())));
	if (chosen == nullptr) {
		place.moveCenter(available.center());
		return place;
	}
	place.moveLeft(std::clamp(place.left(), available.left(), available.right() - place.width() + 1));
	place.moveTop(std::clamp(place.top(), available.top(), available.bottom() - place.height() + 1));
	return place;
}

QSize WindowPlace::availableSize(QWindow *window) const
{
	QScreen *screen = window != nullptr && window->screen() != nullptr ? window->screen() : QGuiApplication::primaryScreen();
	return screen != nullptr ? screen->availableGeometry().size() : QSize();
}

qreal WindowPlace::pixelRatio(QWindow *window) const
{
	return window != nullptr ? window->devicePixelRatio() : 1.0;
}
