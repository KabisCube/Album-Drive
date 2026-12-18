// Images Qt Quick loads by address: album covers (image://artwork/<key>) and each album's scratches
// (image://scratches/<key>). Both run on Qt Quick's image loading threads.
#pragma once

#include <QQuickImageProvider>

class ArtworkStore;

// The cover cropped to its centred square, as case_loader.prepare_case pastes it into the sleeve, at the requested size.
class ArtworkImages : public QQuickImageProvider
{
public:
	explicit ArtworkImages(const ArtworkStore *artworks);
	QImage requestImage(const QString &id, QSize *size, const QSize &requestedSize) override;

private:
	const ArtworkStore *m_artworks;
};

// case_finish.scratch_overlay: one album's scratches painted into the 432 px overlay square.
class ScratchImages : public QQuickImageProvider
{
public:
	ScratchImages();
	QImage requestImage(const QString &id, QSize *size, const QSize &requestedSize) override;
};

