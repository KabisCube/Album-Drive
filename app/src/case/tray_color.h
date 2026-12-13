// case_shell.artwork_tray_color: mostly neutral sleeves with one or two concentrated vivid inks get a tray (the
// case's spine) in that ink's colour; every other sleeve keeps the dark default tray. Returns an invalid QColor then.
// The Python app shrinks the art with Pillow's bicubic resize; that is ported here (pillowResizeRgba) so the counts,
// and so the trays, come out the same. Checked against the Python app by tools/check_tray_colors.py.
#pragma once

#include <QByteArray>
#include <QColor>
#include <QImage>

QColor artworkTrayColor(const QByteArray &artwork);

// Pillow's Image.resize(size) for an RGBA image (Resampling.BICUBIC, through premultiplied "RGBa" and back),
// Pillow 12.3.0's libImaging/Resample.c and Convert.c. image must be Format_RGBA8888.
QImage pillowResizeRgba(const QImage &image, int width, int height);
