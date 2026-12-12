// C++ port of Album Drive's raised controls from themes.py: paint_control, paint_raised_surface,
// KnobIcon.paint, ThemedButton's text (button_text_rect, draw_centered_text) and their helpers.
// Only shapes and colours are computed here; Qt Quick draws them.
#pragma once

#include <QFont>
#include <QJsonObject>
#include <QStringList>
#include <QVariantList>

#include <QVariantMap>

// Everything the scene draws:
//   fills: every control's shapes, bottom to top, as {svg, color, fillRule} maps, in window coordinates
//   icons: each icon button's icon as {rect, unit, pixmapSize, pieces}; pieces are in icon units
//          (main.transport_icon's 32 x 32 drawing) as {svg, fillColor, strokeColor, strokeWidth}
// Notes about anything the port could not match exactly are appended to warnings.
QVariantMap buildControlScene(const QJsonObject &sceneJson, const QFont &buttonFont, QStringList &warnings);
