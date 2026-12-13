// What QML asks for to draw cases: shapes for a case at a place, size and tilt; the shell-and-cover texture; the
// colours and light every case shares for a theme background; and the app's easing curves.
#pragma once

#include <QEasingCurve>
#include <QHash>
#include <QObject>
#include <QSizeF>
#include <QVariantMap>

class CaseFactory : public QObject
{
	Q_OBJECT

public:
	explicit CaseFactory(QObject *parent = nullptr);

	// The area the light and the cases' depth are worked out in: the window.
	Q_INVOKABLE void setView(qreal width, qreal height);
	// One case's shapes at rect (window coordinates) and tilt, with its tray colour ("" for the default tray).
	Q_INVOKABLE QVariantMap geometry(const QString &trayColor, qreal x, qreal y, qreal width, qreal height, qreal angle) const;
	// Nothing to draw yet, with every key the case's QML reads.
	Q_INVOKABLE QVariantMap emptyGeometry() const;
	// The empty case with the album's cover pasted in, for CaseTexture.qml.
	Q_INVOKABLE QVariantMap texture(const QString &trayColor, const QString &artworkUrl);
	// Colours and view-fixed light gradients every case shares for one theme background.
	Q_INVOKABLE QVariantMap palette(const QString &background) const;
	// The app's easing curves: "OutCubic", "InOutCubic" and "Glide" (open_case.GLIDE_EASING).
	Q_INVOKABLE qreal ease(const QString &curve, qreal progress) const;
	// The address of an album's scratch image.
	Q_INVOKABLE QString scratchUrl(const QString &key) const;

private:
	QSizeF m_view;
	QHash<QString, QVariantMap> m_textures;
	QHash<QString, QEasingCurve> m_curves;
};
