// first_run.example_image: a small Albums view painted in one colour choice's colours (the sidebar, the logo, the
// folder rows, two CD cases, the title buttons and the transport bar), as the first time setup's colour cards show it,
// scaled to the card's size as QPixmap.scaled(size, size, KeepAspectRatio, SmoothTransformation) scales it.
#pragma once

#include <QColor>
#include <QImage>
#include <QQuickImageProvider>
#include <QString>

// The example at its own 512 px. A raised control's shadow follows the app's theme background (themes.shadow_color
// with no background: fainter on a light theme).
QImage firstRunExample(const QString &mode, const QColor &themeBackground);

// image://firstrunexample/<mode>/<side>/<theme background without #>: the example scaled to side pixels.
class FirstRunExamples : public QQuickImageProvider
{
public:
	FirstRunExamples();
	QImage requestImage(const QString &id, QSize *size, const QSize &requestedSize) override;
	static constexpr const char *kName = "firstrunexample";
};
