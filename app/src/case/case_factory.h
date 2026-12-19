// What QML asks for to draw cases: shapes for a case at a place, size and tilt; the shell-and-cover texture; the
// colours and light every case shares for a theme background; and the app's easing curves.
#pragma once

#include "case_geometry.h"

#include <QCache>
#include <QEasingCurve>
#include <QHash>
#include <QObject>
#include <QPointF>
#include <QSizeF>
#include <QVariantMap>

class CaseFactory : public QObject
{
	Q_OBJECT
	// Where the view-fixed light gradients start and end in the window; they move when the window is resized.
	Q_PROPERTY(QPointF reflectionStart READ reflectionStart NOTIFY viewChanged)
	Q_PROPERTY(QPointF reflectionEnd READ reflectionEnd NOTIFY viewChanged)
	Q_PROPERTY(QPointF shadeStart READ shadeStart NOTIFY viewChanged)
	Q_PROPERTY(QPointF shadeEnd READ shadeEnd NOTIFY viewChanged)
	// The window's size, which every case's shapes depend on.
	Q_PROPERTY(qreal viewWidth READ viewWidth NOTIFY viewChanged)
	Q_PROPERTY(qreal viewHeight READ viewHeight NOTIFY viewChanged)

public:
	explicit CaseFactory(QObject *parent = nullptr);

	// The area the light and the cases' depth are worked out in: the window. Every case's shapes depend on its width.
	Q_INVOKABLE void setView(qreal width, qreal height);
	// One case's shapes at rect (window coordinates) and tilt, with its tray colour ("" for the default tray). Shapes
	// already built for the same inputs are reused: the cases of one grid column share them.
	Q_INVOKABLE QVariantMap geometry(const QString &trayColor, qreal x, qreal y, qreal width, qreal height, qreal angle) const;
	// A hovered case's rect in the album grid's view (hoverCaseRect), the window being the factory's view.
	Q_INVOKABLE QRectF hoverCase(const QRectF &cell, const QSizeF &size, qreal lift, qreal growthPercent,
		qreal liftPixels, qreal angle, qreal viewLeft, qreal viewWidth, qreal contentTop, qreal contentHeight) const;
	// Nothing to draw yet, with every key the case's QML reads.
	Q_INVOKABLE QVariantMap emptyGeometry() const;
	// The empty case with the album's cover pasted in, for CaseTexture.qml.
	Q_INVOKABLE QVariantMap texture(const QString &trayColor, const QString &artworkUrl);
	// Colours and light gradient stops every case shares for one theme background.
	Q_INVOKABLE QVariantMap palette(const QString &background) const;
	// The app's easing curves: "OutCubic", "InOutCubic" and "Glide" (open_case.GLIDE_EASING).
	Q_INVOKABLE qreal ease(const QString &curve, qreal progress) const;
	// The address of an album's scratch image.
	Q_INVOKABLE QString scratchUrl(const QString &key) const;

	qreal viewWidth() const { return m_view.width(); }
	qreal viewHeight() const { return m_view.height(); }
	QPointF reflectionStart() const { return m_light.reflectionStart; }
	QPointF reflectionEnd() const { return m_light.reflectionEnd; }
	QPointF shadeStart() const { return m_light.shadeStart; }
	QPointF shadeEnd() const { return m_light.shadeEnd; }

signals:
	void viewChanged();

private:
	QSizeF m_view;
	CaseLight m_light;
	// Built shapes by their inputs; a flight makes new inputs every frame, so old ones are dropped past this many.
	static constexpr int kCachedGeometries = 256;
	mutable QCache<QString, QVariantMap> m_geometries{kCachedGeometries};
	QHash<QString, QVariantMap> m_textures;
	QHash<QString, QEasingCurve> m_curves;
};
