// case_finish.finish_for_album: each album's own scratches, seeded from its key (the album folder), so a case keeps
// its wear through sorting and restarts, and the same wear the Python app gave it.
#pragma once

#include <QJsonArray>
#include <QString>

// The album's scratches as [{points: [[x, y] x 11], width, alphas: [10 ints]}], points in 0..1 of the sleeve.
QJsonArray albumScratches(const QString &key);
