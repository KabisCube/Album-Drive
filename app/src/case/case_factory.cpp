#include "case_factory.h"

#include "case_geometry.h"

#include <QColor>
#include <QPointF>
#include <QRectF>
#include <QUrl>
#include <algorithm>

namespace {

// open_case.GLIDE_EASING: one cubic Bezier segment from (0, 0) to (1, 1).
const QPointF kGlideControl1(0.2, 0.0);
const QPointF kGlideControl2(0.0, 1.0);
const QPointF kGlideEnd(1.0, 1.0);

} // namespace

CaseFactory::CaseFactory(QObject *parent)
	: QObject(parent)
{
	m_curves.insert(QStringLiteral("OutCubic"), QEasingCurve(QEasingCurve::OutCubic));
	m_curves.insert(QStringLiteral("InOutCubic"), QEasingCurve(QEasingCurve::InOutCubic));
	QEasingCurve glide(QEasingCurve::BezierSpline);
	glide.addCubicBezierSegment(kGlideControl1, kGlideControl2, kGlideEnd);
	m_curves.insert(QStringLiteral("Glide"), glide);
}

void CaseFactory::setView(qreal width, qreal height)
{
	m_view = QSizeF(width, height);
}

QVariantMap CaseFactory::geometry(const QString &trayColor, qreal x, qreal y, qreal width, qreal height, qreal angle) const
{
	return buildCaseGeometry(QRectF(x, y, width, height), angle, m_view, trayOrDefault(trayColor));
}

QVariantMap CaseFactory::emptyGeometry() const
{
	return emptyCaseGeometry();
}

QVariantMap CaseFactory::texture(const QString &trayColor, const QString &artworkUrl)
{
	const QString key = trayColor + QLatin1Char('|') + artworkUrl;
	auto cached = m_textures.constFind(key);
	if (cached != m_textures.constEnd())
		return *cached;
	const QVariantMap result = buildCaseTexture(trayOrDefault(trayColor), artworkUrl);
	m_textures.insert(key, result);
	return result;
}

QVariantMap CaseFactory::palette(const QString &background) const
{
	return themePalette(QColor(background), m_view);
}

qreal CaseFactory::ease(const QString &curve, qreal progress) const
{
	return m_curves.value(curve).valueForProgress(std::clamp(double(progress), 0.0, 1.0));
}

QString CaseFactory::scratchUrl(const QString &key) const
{
	return QStringLiteral("image://scratches/") + QString::fromLatin1(QUrl::toPercentEncoding(key));
}
