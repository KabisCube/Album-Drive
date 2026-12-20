#include "first_run_examples.h"

#include "controls/raised_shapes.h"

#include <QFont>
#include <QGuiApplication>
#include <QHash>
#include <QPainter>
#include <QPainterPath>
#include <QPen>
#include <QPointF>
#include <QRectF>

#include <array>

namespace {

// example_image's palettes: background, text, button, accent, rail. The fixed ones are first_run.FIXED_THEMES' by
// fixed_palette (theme_background_color, theme_text_color, theme_highlight_color, theme_accent_color,
// theme_background_accent_color).
struct ExamplePalette {
	QColor background, text, button, accent, rail;
};
ExamplePalette examplePalette(const QString &mode)
{
	static const QHash<QString, std::array<const char *, 5>> palettes{
		{QStringLiteral("any"), {"#7f8459", "#e8dfc4", "#465640", "#f0883a", "#c7b27a"}},
		{QStringLiteral("dark"), {"#26242c", "#e9efec", "#8a9656", "#d85a42", "#3d4c67"}},
		{QStringLiteral("light"), {"#fadcc7", "#592430", "#886e91", "#de6c71", "#e4988a"}},
		{QStringLiteral("fixed_dark"), {"#2e2426", "#bfa799", "#815948", "#d77341", "#4a322d"}},
		{QStringLiteral("fixed_light"), {"#eee4c4", "#816555", "#d6c399", "#da7d5d", "#97774b"}},
	};
	const std::array<const char *, 5> colors = palettes.value(mode, palettes.value(QStringLiteral("any")));
	return {QColor(colors[0]), QColor(colors[1]), QColor(colors[2]), QColor(colors[3]), QColor(colors[4])};
}

constexpr int kExampleSide = 512;
// themes.CONTROL_HEADROOM, and the darker() percentages paint_control and the logo's shadow use.
constexpr double kControlHeadroom = 12;
constexpr int kBodyDarker = 125;
constexpr int kLogoShadowDarker = 150;
// paint_control(depth=7, rounding=30): a control's depth and its corners' share of its half side.
constexpr double kControlDepth = 7;
constexpr double kControlRounding = 30;
constexpr double kPercent = 100;
// paint_case's drop shadow alpha (shadow_color(70, background)).
constexpr int kCaseShadowAlpha = 70;
// paint_cover: the paper on a dark example is lightened this much (QColor.lighter).
constexpr int kPaperLighter = 106;

// themes.paint_control on a pixmap (no widget: control_offset is straight down, the depth), unpressed, with its
// shadow; rounding is a share of the face's half side.
void paintControl(QPainter &painter, const QRectF &rect, const QColor &color, const QColor &themeBackground)
{
	const QPointF offset(0, kControlDepth);
	const QRectF raised = rect.adjusted(kControlHeadroom, kControlHeadroom, -kControlHeadroom, 0).translated(-offset);
	const QRectF &face = raised;
	const double radius = std::min(face.width(), face.height()) / 2 * kControlRounding / kPercent;
	const QPainterPath front = raised::roundedRectPath(face, radius);
	const QPainterPath body = raised::controlBody(raised.width(), raised.height(), radius, offset.x(), offset.y())
		.translated(raised.topLeft());
	const QPointF shadow = raised::controlShadow(kControlDepth);
	const QPainterPath footprint = raised::controlShadowBody(face.width(), face.height(), radius, offset.x(), offset.y(),
		shadow.x(), shadow.y()).translated(face.topLeft());
	painter.fillPath(footprint, raised::shadowColor(themeBackground));
	painter.fillPath(body, color.darker(kBodyDarker));
	painter.fillPath(front, color);
}

// paint_cover: the paper (on a dark example the lightest of the text, rail and button colours; else the background
// lightened) and three discs, clipped to the cover.
void paintCover(QPainter &painter, const QRectF &rect, const ExamplePalette &colors)
{
	QColor paper = colors.background.lighter(kPaperLighter);
	if (colors.text.lightnessF() > colors.background.lightnessF()) {
		// max(text, rail, button, key=lightnessF): the first of the lightest.
		paper = colors.text;
		for (const QColor &candidate : {colors.rail, colors.button})
			if (candidate.lightnessF() > paper.lightnessF())
				paper = candidate;
	}
	painter.fillRect(rect, paper);
	painter.save();
	painter.setClipRect(rect);
	painter.setPen(Qt::NoPen);
	const double x = rect.x(), y = rect.y(), side = rect.width();
	painter.setBrush(colors.accent);
	painter.drawEllipse(QRectF(x + side * .56, y + side * .14, side * .26, side * .26));
	painter.setBrush(colors.button);
	painter.drawEllipse(QRectF(x - side * .3, y + side * .5, side * 1.1, side));
	painter.setBrush(paper != colors.text ? colors.text : colors.rail);
	painter.drawEllipse(QRectF(x + side * .3, y + side * .66, side, side));
	painter.restore();
}

// paint_case: a drop shadow, the grey case, its dark spine and the cover.
void paintCase(QPainter &painter, double x, double y, double side, const ExamplePalette &colors)
{
	const double spine = side * .13;
	const double edge = side * .035;
	constexpr double kCornerRadius = 4;
	constexpr double kShadowLeft = 4, kShadowDown = 3, kShadowGrowth = 5, kSpineInset = 3;
	painter.setPen(Qt::NoPen);
	painter.setBrush(raised::shadowColor(colors.background, kCaseShadowAlpha));
	painter.drawRoundedRect(QRectF(x - kShadowLeft, y + kShadowDown, side + kShadowLeft, side + kShadowGrowth),
		kCornerRadius, kCornerRadius);
	painter.setBrush(QColor(QStringLiteral("#d6d6d2")));
	painter.drawRoundedRect(QRectF(x, y, side, side), kCornerRadius, kCornerRadius);
	painter.fillRect(QRectF(x + kSpineInset, y + kSpineInset, spine, side - 2 * kSpineInset), QColor(QStringLiteral("#2f332f")));
	paintCover(painter, QRectF(x + spine + edge, y + edge, side - spine - edge * 2, side - edge * 2), colors);
}

}  // namespace

QImage firstRunExample(const QString &mode, const QColor &themeBackground)
{
	const ExamplePalette colors = examplePalette(mode);
	QImage image(kExampleSide, kExampleSide, QImage::Format_ARGB32_Premultiplied);
	image.fill(colors.background);
	QPainter painter(&image);
	painter.setRenderHint(QPainter::Antialiasing);
	painter.setPen(Qt::NoPen);
	// The sidebar's two panels, in the background (panel = background).
	constexpr double kPanelRadius = 6;
	painter.setBrush(colors.background);
	painter.drawRoundedRect(QRectF(16, 16, 164, 54), kPanelRadius, kPanelRadius);
	painter.drawRoundedRect(QRectF(16, 82, 164, 214), kPanelRadius, kPanelRadius);
	// The logo: QApplication.font() at 27 px bold, over its shadow 2 px right and 3 px down.
	constexpr int kLogoPixelSize = 27;
	QFont font = QGuiApplication::font();
	font.setPixelSize(kLogoPixelSize);
	font.setBold(true);
	painter.setFont(font);
	const QString logo = QStringLiteral("Album Drive");
	painter.setPen(colors.accent.darker(kLogoShadowDarker));
	painter.drawText(QRectF(18, 19, 164, 54), Qt::AlignCenter, logo);
	painter.setPen(colors.accent);
	painter.drawText(QRectF(16, 16, 164, 54), Qt::AlignCenter, logo);
	// The folder rows: an arrow and a bar each, 38 px apart.
	constexpr std::array<double, 5> kRowWidths{98, 74, 110, 84, 66};
	constexpr double kFirstRowY = 106, kRowStep = 38, kArrowHalf = 9, kArrowLeft = 30, kArrowTip = 44, kBarLeft = 58;
	constexpr double kBarPen = 9;
	for (size_t row = 0; row < kRowWidths.size(); ++row) {
		const double y = kFirstRowY + double(row) * kRowStep;
		painter.setPen(Qt::NoPen);
		painter.setBrush(colors.text);
		const std::array<QPointF, 3> arrow{QPointF(kArrowLeft, y - kArrowHalf), QPointF(kArrowLeft, y + kArrowHalf),
			QPointF(kArrowTip, y)};
		painter.drawConvexPolygon(arrow.data(), int(arrow.size()));
		painter.setPen(QPen(colors.text, kBarPen, Qt::SolidLine, Qt::RoundCap));
		painter.drawLine(QPointF(kBarLeft, y), QPointF(kBarLeft + kRowWidths[row], y));
	}
	paintCase(painter, 44, 308, 112, colors);
	paintCase(painter, 206, 96, 286, colors);
	// The title bar's two buttons.
	for (const double left : {344.0, 424.0})
		paintControl(painter, QRectF(left - kControlHeadroom, 16 - kControlHeadroom, 72 + 2 * kControlHeadroom,
			50 + kControlHeadroom), colors.button, themeBackground);
	// The timeline: the rail, its played part, the play button and the knob, and the pause bars.
	constexpr double kGrooveRadius = 5;
	painter.setPen(Qt::NoPen);
	painter.setBrush(colors.rail);
	painter.drawRoundedRect(QRectF(100, 456, 392, 34), kGrooveRadius, kGrooveRadius);
	painter.setBrush(colors.button);
	painter.drawRoundedRect(QRectF(100, 456, 200, 34), kGrooveRadius, kGrooveRadius);
	paintControl(painter, QRectF(16 - kControlHeadroom, 446 - kControlHeadroom, 66 + 2 * kControlHeadroom,
		50 + kControlHeadroom), colors.accent, themeBackground);
	paintControl(painter, QRectF(284 - kControlHeadroom, 448 - kControlHeadroom, 36 + 2 * kControlHeadroom,
		46 + kControlHeadroom), colors.button, themeBackground);
	painter.setBrush(colors.background);
	painter.drawRect(QRectF(39, 460, 7, 20));
	painter.drawRect(QRectF(52, 460, 7, 20));
	painter.end();
	return image;
}

FirstRunExamples::FirstRunExamples()
	: QQuickImageProvider(QQuickImageProvider::Image)
{
}

QImage FirstRunExamples::requestImage(const QString &id, QSize *size, const QSize &requestedSize)
{
	Q_UNUSED(requestedSize);
	const QStringList parts = id.split(QLatin1Char('/'));
	const QString mode = parts.value(0);
	const int side = parts.value(1).toInt();
	const QColor themeBackground(QLatin1Char('#') + parts.value(2));
	QImage image = firstRunExample(mode, themeBackground);
	if (side > 0)
		image = image.scaled(side, side, Qt::KeepAspectRatio, Qt::SmoothTransformation);
	if (size != nullptr)
		*size = image.size();
	return image;
}
