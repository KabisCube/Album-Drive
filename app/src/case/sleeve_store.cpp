#include "sleeve_store.h"

#include "case/case_geometry.h"

#include <QCryptographicHash>
#include <QFileInfo>
#include <QGlyphRun>
#include <QMutexLocker>
#include <QPainter>
#include <QPainterPath>
#include <QRawFont>
#include <QSettings>
#include <QTextLayout>
#include <QTransform>
#include <QUrl>

#include <algorithm>

namespace {
// themes.MARKER_COLOR_DEFAULT and NUMERIC_DEFAULTS['handwriting_font_size'].
const QColor kDefaultInk(QStringLiteral("#1b2834"));
constexpr int kDefaultMaximumSize = 34;
// main.SLEEVE_PAPER: the plain cream sleeve.
const QColor kSleevePaper(QStringLiteral("#f2efdf"));
// cd_case_image: the title keeps this far inside the sleeve, in case units.
constexpr double kTitleInset = 7;
// handwritten_title_path: the title's tilt in degrees, the smallest size tried (sizes down to one above it), and
// the gap under each line: a share of the size, at least kSmallestLineGap.
constexpr double kTitleTilt = -4;
constexpr int kBelowSmallestSize = 5;
constexpr double kLineGapShare = 0.14;
constexpr double kSmallestLineGap = 2;
// PlayerWindow.artist_handwriting: the settings group of each artist's font, and how much of the digest (hex
// digits) picks the first font tried.
const QString kArtistHandwritingGroup = QStringLiteral("artist_handwriting");
constexpr int kDigestPickDigits = 8;
constexpr int kHexBase = 16;
const QString kSleeveScheme = QStringLiteral("image://sleeve/");

// handwritten_title_path: the title's glyph outlines (overshoots and tilt included) at the largest size, from
// maximum down, whose lines fit inside area, each line centred, the block centred in area; scaled down if even the
// smallest size does not fit.
QPainterPath handwrittenTitlePath(const QString &title, const QFont &baseFont, const QRectF &area, int maximum)
{
	QFont font(baseFont);
	QTransform rotation;
	rotation.rotate(kTitleTilt);
	QPainterPath path;
	for (int size = maximum; size > kBelowSmallestSize; --size) {
		font.setPixelSize(size);
		QTextLayout layout(title, font);
		QTextOption option;
		option.setWrapMode(QTextOption::WordWrap);
		layout.setTextOption(option);
		path = QPainterPath();
		path.setFillRule(Qt::WindingFill);
		double y = 0;
		layout.beginLayout();
		while (true) {
			QTextLine line = layout.createLine();
			if (!line.isValid())
				break;
			line.setLineWidth(area.width());
			QPainterPath ink;
			ink.setFillRule(Qt::WindingFill);
			for (const QGlyphRun &run : line.glyphRuns()) {
				const QRawFont raw = run.rawFont();
				const QList<quint32> glyphs = run.glyphIndexes();
				const QList<QPointF> positions = run.positions();
				for (qsizetype index = 0; index < glyphs.size(); ++index)
					ink.addPath(raw.pathForGlyph(glyphs.at(index)).translated(positions.at(index)));
			}
			const QRectF bounds = ink.boundingRect();
			if (!ink.isEmpty()) {
				ink.translate((area.width() - bounds.width()) / 2 - bounds.left(), y - bounds.top());
				path.addPath(ink);
				y += bounds.height() + std::max(kSmallestLineGap, size * kLineGapShare);
			}
		}
		layout.endLayout();
		path = rotation.map(path);
		const QRectF bounds = path.boundingRect();
		if (bounds.width() <= area.width() && bounds.height() <= area.height())
			break;
	}
	// Unusually long titles that still do not fit at the smallest size.
	QRectF bounds = path.boundingRect();
	if (bounds.width() > area.width() || bounds.height() > area.height()) {
		const double scale = std::min(area.width() / bounds.width(), area.height() / bounds.height());
		path = QTransform::fromScale(scale, scale).map(path);
		bounds = path.boundingRect();
	}
	path.translate(area.center() - bounds.center());
	return path;
}

}

QImage paintSleeve(const Sleeve &sleeve)
{
	const QRectF box = textureSleeveBox();
	QImage image(box.size().toSize(), QImage::Format_ARGB32_Premultiplied);
	image.fill(kSleevePaper);
	QPainter painter(&image);
	painter.setRenderHint(QPainter::Antialiasing);
	painter.setRenderHint(QPainter::SmoothPixmapTransform);
	painter.translate(-box.topLeft());
	painter.scale(texturePixelsPerUnit(), texturePixelsPerUnit());
	const QRectF sleeveRect = textureSleeveRect();
	painter.setClipRect(sleeveRect);
	// No title (the blank sleeve a loading case shows): the paper alone, and no font to look up.
	if (sleeve.title.isEmpty())
		return image;
	// case_ink_style passes the font on as its description (QFont.toString), read back with fromString.
	QFont chosen(sleeve.family);
	chosen.setStyleName(sleeve.style);
	QFont font;
	font.fromString(chosen.toString());
	const QPainterPath ink = handwrittenTitlePath(sleeve.title, font,
		sleeveRect.adjusted(kTitleInset, kTitleInset, -kTitleInset, -kTitleInset), sleeve.maximumSize);
	painter.setPen(Qt::NoPen);
	painter.setBrush(sleeve.ink);
	painter.drawPath(ink);
	painter.end();
	return image;
}

SleeveStore::SleeveStore(const QList<HandwritingFont> &fonts, QObject *parent)
	: QObject(parent), m_fonts(fonts), m_ink(kDefaultInk), m_maximumSize(kDefaultMaximumSize)
{
}

QString SleeveStore::ink() const
{
	QMutexLocker lock(&m_mutex);
	return m_ink.name();
}

void SleeveStore::setInk(const QString &ink)
{
	// main.apply_settings: an unreadable colour is the default.
	const QColor wanted = QColor(ink).isValid() ? QColor(ink) : kDefaultInk;
	{
		QMutexLocker lock(&m_mutex);
		if (wanted == m_ink)
			return;
		m_ink = wanted;
		++m_styleRevision;
	}
	emit restyled();
}

int SleeveStore::maximumSize() const
{
	QMutexLocker lock(&m_mutex);
	return m_maximumSize;
}

void SleeveStore::setMaximumSize(int size)
{
	{
		QMutexLocker lock(&m_mutex);
		if (size == m_maximumSize)
			return;
		m_maximumSize = size;
		++m_styleRevision;
	}
	emit restyled();
}

HandwritingFont SleeveStore::artistFont(const QString &artistFolder) const
{
	if (m_fonts.isEmpty())
		return {};
	const QFileInfo folderInfo(artistFolder);
	const QString resolved = folderInfo.canonicalFilePath().isEmpty() ? folderInfo.absoluteFilePath()
		: folderInfo.canonicalFilePath();
	const QString identity = QString(resolved).replace(QLatin1Char('\\'), QLatin1Char('/')).toCaseFolded();
	const QString digest = QString::fromLatin1(QCryptographicHash::hash(identity.toUtf8(),
		QCryptographicHash::Sha256).toHex());
	QSettings settings(QStringLiteral("Album Drive"), QStringLiteral("Album Drive"));
	settings.beginGroup(kArtistHandwritingGroup);
	const QString saved = settings.value(digest).toString();
	for (const HandwritingFont &font : m_fonts)
		if (font.id == saved)
			return font;
	QSet<QString> used;
	for (const QString &key : settings.childKeys())
		used.insert(settings.value(key).toString());
	const qsizetype offset = qsizetype(digest.left(kDigestPickDigits).toULongLong(nullptr, kHexBase) % m_fonts.size());
	HandwritingFont chosen = m_fonts.at(offset);
	for (qsizetype step = 0; step < m_fonts.size(); ++step) {
		const HandwritingFont &font = m_fonts.at((offset + step) % m_fonts.size());
		if (!used.contains(font.id)) {
			chosen = font;
			break;
		}
	}
	settings.setValue(digest, chosen.id);
	settings.endGroup();
	return chosen;
}

void SleeveStore::remember(const QString &key, const QString &title, const QString &albumFolder)
{
	const HandwritingFont font = artistFont(QFileInfo(albumFolder).absolutePath());
	QMutexLocker lock(&m_mutex);
	Sleeve &sleeve = m_sleeves[key];
	sleeve.title = title;
	sleeve.family = font.family;
	sleeve.style = font.style;
}

QString SleeveStore::url(const QString &key, int revision) const
{
	QMutexLocker lock(&m_mutex);
	return kSleeveScheme + QString::fromLatin1(QUrl::toPercentEncoding(key)) + QLatin1Char('/')
		+ QString::number(revision) + QLatin1Char('-') + QString::number(m_styleRevision);
}

QString SleeveStore::restyledUrl(const QString &url) const
{
	if (!url.startsWith(kSleeveScheme))
		return url;
	const QString revision = url.section(QLatin1Char('/'), -1).section(QLatin1Char('-'), 0, 0);
	QMutexLocker lock(&m_mutex);
	return url.section(QLatin1Char('/'), 0, -2) + QLatin1Char('/') + revision + QLatin1Char('-')
		+ QString::number(m_styleRevision);
}

Sleeve SleeveStore::sleeve(const QString &key) const
{
	QMutexLocker lock(&m_mutex);
	Sleeve found = m_sleeves.value(key);
	found.ink = m_ink;
	found.maximumSize = m_maximumSize;
	return found;
}

SleeveImages::SleeveImages(const SleeveStore *sleeves)
	: QQuickImageProvider(QQuickImageProvider::Image), m_sleeves(sleeves)
{
}

QImage SleeveImages::requestImage(const QString &id, QSize *size, const QSize &requestedSize)
{
	// The id is the percent-encoded key (which holds no "/"), then "/" and the revisions.
	const QString key = QUrl::fromPercentEncoding(id.section(QLatin1Char('/'), 0, 0).toLatin1());
	QImage image = paintSleeve(m_sleeves->sleeve(key));
	if (requestedSize.isValid() && !requestedSize.isEmpty() && requestedSize != image.size())
		image = image.scaled(requestedSize, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
	if (size)
		*size = image.size();
	return image;
}
