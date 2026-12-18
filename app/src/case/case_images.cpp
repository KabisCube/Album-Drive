#include "case_images.h"

#include "case/artwork_image.h"
#include "case/case_finish.h"
#include "case/case_geometry.h"
#include "library/album_list_model.h"

#include <QUrl>
#include <algorithm>

ArtworkImages::ArtworkImages(const ArtworkStore *artworks)
	: QQuickImageProvider(QQuickImageProvider::Image), m_artworks(artworks)
{
}

QImage ArtworkImages::requestImage(const QString &id, QSize *size, const QSize &requestedSize)
{
	// The id is the percent-encoded key (which holds no "/"), then "/" and the cover's revision.
	const QString encodedKey = id.section(QLatin1Char('/'), 0, 0);
	const QImage decoded = decodeArtwork(m_artworks->artwork(QUrl::fromPercentEncoding(encodedKey.toLatin1())));
	if (decoded.isNull())
		return {};
	const int side = std::min(decoded.width(), decoded.height());
	QImage square = decoded.copy((decoded.width() - side) / 2, (decoded.height() - side) / 2, side, side);
	if (requestedSize.isValid() && !requestedSize.isEmpty())
		square = square.scaled(requestedSize, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
	if (size)
		*size = square.size();
	return square;
}

ScratchImages::ScratchImages()
	: QQuickImageProvider(QQuickImageProvider::Image)
{
}

QImage ScratchImages::requestImage(const QString &id, QSize *size, const QSize &)
{
	const QImage overlay = paintScratchOverlay(albumScratches(QUrl::fromPercentEncoding(id.toLatin1())));
	if (size)
		*size = overlay.size();
	return overlay;
}

