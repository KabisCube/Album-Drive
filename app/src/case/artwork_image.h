// Decodes cover art bytes. The format is taken from the file signature for the formats covers come in, so Qt's own
// plugin decodes them: left to guess from content, Qt on a desktop with KDE's kimageformats hands some JPEGs to the
// camera RAW plugin ("raw"), which decodes them differently (found with tools/check_tray_colors.py).
#pragma once

#include <QByteArray>
#include <QImage>

QImage decodeArtwork(const QByteArray &bytes);
