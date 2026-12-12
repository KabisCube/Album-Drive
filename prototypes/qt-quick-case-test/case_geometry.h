// C++ port of the geometry in Album Drive's case_geometry.py, case_shell.py, case_finish.py and the
// raised-control helpers of themes.py. Only shapes, colours and gradient stops are computed here;
// nothing is painted. Qt Quick draws the results.
#pragma once

#include <QImage>
#include <QJsonArray>

#include <QColor>
#include <QJsonObject>
#include <QVariantMap>

// Everything one case needs, as QML-friendly values. Paths are SVG path data strings.
QVariantMap buildCase(const QJsonObject &caseJson, const QJsonObject &sceneJson);

// The shell-and-artwork texture shared by all cases with the same tray colour, in texture pixels.
QVariantMap buildCaseTexture(const QJsonObject &sceneJson, const QString &artworkUrl);

// One case's scratches painted with QPainter into the 432 px overlay, as case_finish.scratch_overlay paints them.
QImage paintScratchOverlay(const QJsonArray &scratches);
