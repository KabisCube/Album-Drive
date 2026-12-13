// app_theme.artwork_theme_colors: the five theme colours the Python app picks from an album's cover, which the
// window fades to while that album plays (PlayerWindow.theme_from_now_playing). Ported exactly, with Python's float
// sum, rounding and tie-breaking, so the same cover gives the same colours; checked against the Python app by
// tools/check_theme_colors.py. Only the theme mode 'any' (themes.ARTWORK_THEME_MODE_DEFAULT) is ported: there is no
// setting for the others yet.
#pragma once

#include <QByteArray>
#include <QColor>

#include <optional>

struct ThemeColors
{
	QColor background;        // themeBackground
	QColor text;              // textColor
	QColor highlight;         // themeHighlight (also the logo, brandTextColor)
	QColor accent;            // themeAccent (also buttonFill and timelineColor)
	QColor backgroundAccent;  // themeBackgroundAccent (also the button text and icons)
};

// Empty when the art cannot be read or has no opaque pixels (Python's None): the window keeps the default theme.
std::optional<ThemeColors> artworkThemeColors(const QByteArray &artwork);
