// What QML asks for while animating: case geometry, scratches, textures, theme palettes and easing values.
// Calls that run every animation frame are timed, so the test can report the CPU cost of the C++ port.
#pragma once

#include <QColor>
#include <QElapsedTimer>
#include <QEasingCurve>
#include <QHash>
#include <QJsonObject>
#include <QObject>
#include <QSizeF>
#include <QUrl>
#include <QVariantMap>

class CaseFactory : public QObject
{
	Q_OBJECT
	Q_PROPERTY(int albumCount READ albumCount CONSTANT)

public:
	CaseFactory(const QJsonObject &sceneJson, const QUrl &sceneFolder, QObject *parent = nullptr);

	int albumCount() const;

	// The view the album grid fills; extrusion direction and the light field depend on it.
	Q_INVOKABLE void setView(qreal width, qreal height);
	// One album's case shapes at rect (view coordinates) and tilt. Timed.
	Q_INVOKABLE QVariantMap geometry(int album, qreal x, qreal y, qreal width, qreal height, qreal angle);
	Q_INVOKABLE QVariantList scratches(int album) const;
	Q_INVOKABLE QVariantMap texture(int album);
	// Theme colours at a point of the fade from the dark theme (0) to the light theme (1), mixed per
	// channel the way PlayerWindow's theme fade does. Timed.
	Q_INVOKABLE QVariantMap palette(qreal themeMix);
	// The app's easing curves: "OutCubic", "InOutCubic" and "Glide" (open_case.GLIDE_EASING).
	Q_INVOKABLE qreal ease(const QString &curve, qreal progress) const;

	Q_INVOKABLE void resetTiming();
	// {calls, totalMs, averageMs, maxMs} for timed calls since resetTiming.
	Q_INVOKABLE QVariantMap timing() const;

private:
	void record(qint64 nanoseconds);

	QJsonObject m_scene;
	QUrl m_sceneFolder;
	QSizeF m_view;
	QColor m_darkBackground;
	QColor m_lightBackground;
	QHash<int, QVariantMap> m_textures;
	QHash<QString, QEasingCurve> m_curves;
	int m_timedCalls = 0;
	qint64 m_timedTotal = 0;
	qint64 m_timedMax = 0;
};
