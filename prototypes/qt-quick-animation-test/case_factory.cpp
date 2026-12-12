#include "case_factory.h"

#include "case_geometry.h"

#include <QJsonArray>
#include <QPointF>
#include <cmath>

namespace {

constexpr double kNanosecondsPerMillisecond = 1e6;
// open_case.GLIDE_EASING: one cubic Bezier segment from (0, 0) to (1, 1).
const QPointF kGlideControl1(0.2, 0.0);
const QPointF kGlideControl2(0.0, 1.0);
const QPointF kGlideEnd(1.0, 1.0);

QColor mixedColor(const QColor &first, const QColor &second, double amount)
{
	// PlayerWindow's theme fade: round(a + (b - a) * amount) per channel.
	auto channel = [amount](int from, int to) { return int(std::nearbyint(from + (to - from) * amount)); };
	return QColor(channel(first.red(), second.red()), channel(first.green(), second.green()), channel(first.blue(), second.blue()));
}

} // namespace

CaseFactory::CaseFactory(const QJsonObject &sceneJson, const QUrl &sceneFolder, QObject *parent)
	: QObject(parent), m_scene(sceneJson), m_sceneFolder(sceneFolder)
{
	const QJsonObject themes = sceneJson.value(QStringLiteral("themes")).toObject();
	m_darkBackground = QColor(themes.value(QStringLiteral("dark")).toObject().value(QStringLiteral("themeBackground")).toString());
	m_lightBackground = QColor(themes.value(QStringLiteral("light")).toObject().value(QStringLiteral("themeBackground")).toString());
	m_curves.insert(QStringLiteral("OutCubic"), QEasingCurve(QEasingCurve::OutCubic));
	m_curves.insert(QStringLiteral("InOutCubic"), QEasingCurve(QEasingCurve::InOutCubic));
	QEasingCurve glide(QEasingCurve::BezierSpline);
	glide.addCubicBezierSegment(kGlideControl1, kGlideControl2, kGlideEnd);
	m_curves.insert(QStringLiteral("Glide"), glide);
}

int CaseFactory::albumCount() const
{
	return m_scene.value(QStringLiteral("albums")).toArray().size();
}

void CaseFactory::setView(qreal width, qreal height)
{
	m_view = QSizeF(width, height);
}

QVariantMap CaseFactory::geometry(int album, qreal x, qreal y, qreal width, qreal height, qreal angle)
{
	QElapsedTimer clock;
	clock.start();
	const QJsonObject albumJson = m_scene.value(QStringLiteral("albums")).toArray().at(album).toObject();
	const QJsonObject artwork = m_scene.value(QStringLiteral("artworks")).toArray()
		.at(albumJson.value(QStringLiteral("artwork")).toInt()).toObject();
	const QVariantMap result = buildCaseGeometry(QRectF(x, y, width, height), angle, m_view,
		trayOrDefault(artwork.value(QStringLiteral("trayColor")).toString()));
	record(clock.nsecsElapsed());
	return result;
}

QVariantList CaseFactory::scratches(int album) const
{
	const QJsonObject albumJson = m_scene.value(QStringLiteral("albums")).toArray().at(album).toObject();
	return scratchSegments(albumJson.value(QStringLiteral("scratches")).toArray());
}

QVariantMap CaseFactory::texture(int album)
{
	const QJsonObject albumJson = m_scene.value(QStringLiteral("albums")).toArray().at(album).toObject();
	const int artworkIndex = albumJson.value(QStringLiteral("artwork")).toInt();
	auto cached = m_textures.constFind(artworkIndex);
	if (cached != m_textures.constEnd())
		return *cached;
	const QJsonObject artwork = m_scene.value(QStringLiteral("artworks")).toArray().at(artworkIndex).toObject();
	const QString file = artwork.value(QStringLiteral("file")).toString();
	const QString url = m_sceneFolder.resolved(QUrl(file)).toString();
	const QVariantMap result = buildCaseTexture(m_scene, trayOrDefault(artwork.value(QStringLiteral("trayColor")).toString()), url);
	m_textures.insert(artworkIndex, result);
	return result;
}

QVariantMap CaseFactory::palette(qreal themeMix)
{
	QElapsedTimer clock;
	clock.start();
	const QVariantMap result = themePalette(mixedColor(m_darkBackground, m_lightBackground, themeMix), m_view);
	record(clock.nsecsElapsed());
	return result;
}

qreal CaseFactory::ease(const QString &curve, qreal progress) const
{
	return m_curves.value(curve).valueForProgress(std::max(0.0, std::min(1.0, double(progress))));
}

void CaseFactory::resetTiming()
{
	m_timedCalls = 0;
	m_timedTotal = 0;
	m_timedMax = 0;
}

QVariantMap CaseFactory::timing() const
{
	const double totalMs = m_timedTotal / kNanosecondsPerMillisecond;
	return {{QStringLiteral("calls"), m_timedCalls},
			{QStringLiteral("totalMs"), totalMs},
			{QStringLiteral("averageMs"), m_timedCalls ? totalMs / m_timedCalls : 0.0},
			{QStringLiteral("maxMs"), m_timedMax / kNanosecondsPerMillisecond}};
}

void CaseFactory::record(qint64 nanoseconds)
{
	m_timedCalls += 1;
	m_timedTotal += nanoseconds;
	m_timedMax = std::max(m_timedMax, nanoseconds);
}
