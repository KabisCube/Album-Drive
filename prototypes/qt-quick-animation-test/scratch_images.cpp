#include "scratch_images.h"

#include "case_geometry.h"

#include <QJsonObject>

ScratchImages::ScratchImages(const QJsonArray &albums) : QQuickImageProvider(QQuickImageProvider::Image), m_albums(albums) {}

QImage ScratchImages::requestImage(const QString &id, QSize *size, const QSize &requestedSize)
{
	Q_UNUSED(requestedSize)  // always the app's overlay size; the item scales it like drawPixmap does
	bool isNumber = false;
	const int album = id.toInt(&isNumber);
	if (!isNumber || album < 0 || album >= m_albums.size())
		return {};
	const QImage overlay = paintScratchOverlay(m_albums.at(album).toObject().value(QStringLiteral("scratches")).toArray());
	if (size)
		*size = overlay.size();
	return overlay;
}
