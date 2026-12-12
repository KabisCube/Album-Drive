// Serves each album's scratch overlay as an image, painted once with QPainter the way the app paints it
// (case_finish.scratch_overlay), so a case shows one textured rectangle instead of a Shape per scratch segment.
// URL: image://scratches/<album index>
#pragma once

#include <QJsonArray>
#include <QQuickImageProvider>

class ScratchImages : public QQuickImageProvider
{
public:
	explicit ScratchImages(const QJsonArray &albums);
	QImage requestImage(const QString &id, QSize *size, const QSize &requestedSize) override;

private:
	QJsonArray m_albums;
};
