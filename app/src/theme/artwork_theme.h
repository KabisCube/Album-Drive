// app_theme.artwork_theme_colors: the five theme colours the Python app picks from an album's cover, which the
// window fades to while that album plays (PlayerWindow.theme_from_now_playing). Ported exactly, with Python's float
// sum, rounding and tie-breaking, so the same cover gives the same colours; checked against the Python app by
// tools/check_theme_colors.py. The theme brightness (artwork_theme_mode) picks the side: 'light' or 'dark', or 'any'
// (themes.ARTWORK_THEME_MODE_DEFAULT) for the side the cover suits (theme_side).
#pragma once

#include <QByteArray>
#include <QColor>
#include <QString>

#include <optional>

struct ThemeColors
{
	QColor background;        // themeBackground
	QColor text;              // textColor
	QColor highlight;         // themeHighlight (also the logo, brandTextColor)
	QColor accent;            // themeAccent (also buttonFill and timelineColor)
	QColor backgroundAccent;  // themeBackgroundAccent (also the button text and icons)
};

enum class ArtworkThemeMode { Any, Light, Dark };
// The setting's value ("any", "light" or "dark"); anything else is 'any'.
ArtworkThemeMode artworkThemeMode(const QString &value);

// Empty when the art cannot be read or has no opaque pixels (Python's None): the window keeps the default theme.
std::optional<ThemeColors> artworkThemeColors(const QByteArray &artwork, ArtworkThemeMode mode = ArtworkThemeMode::Any);
