// The window's colours: the default theme, or the playing album's cover colours (artwork_theme.h), faded between as
// PlayerWindow.theme_from_now_playing does: linearly over themes.NUMERIC_DEFAULTS['theme_fade_seconds'], from the
// colours shown at that moment, each channel rounded. Cases keep the colours they had when a fade began until it
// ends (PlayerWindow.freeze_case_theme), so they are not redrawn on every step; settledBackground is what they use.
#pragma once

#include "theme/artwork_theme.h"

#include <QColor>
#include <QHash>
#include <QObject>
#include <QVariantAnimation>
#include <QVariantMap>

class ArtworkStore;

class ThemeFade : public QObject
{
	Q_OBJECT
	Q_PROPERTY(QColor background READ background NOTIFY colorsChanged)
	Q_PROPERTY(QColor text READ text NOTIFY colorsChanged)
	Q_PROPERTY(QColor highlight READ highlight NOTIFY colorsChanged)
	Q_PROPERTY(QColor accent READ accent NOTIFY colorsChanged)
	Q_PROPERTY(QColor backgroundAccent READ backgroundAccent NOTIFY colorsChanged)
	// The base under the raised panels: the background darkened by themes.PANEL_SHADE.
	Q_PROPERTY(QColor panel READ panel NOTIFY colorsChanged)
	// The sunken folder list: half as dark as the panels (themes.WELL_SHADE).
	Q_PROPERTY(QColor well READ well NOTIFY colorsChanged)
	Q_PROPERTY(QColor settledBackground READ settledBackground NOTIFY settledBackgroundChanged)

public:
	explicit ThemeFade(ArtworkStore *artworks, QObject *parent = nullptr);

	QColor background() const;
	QColor text() const;
	QColor highlight() const;
	QColor accent() const;
	QColor backgroundAccent() const;
	QColor panel() const;
	QColor well() const;
	QColor settledBackground() const;

	// Fades to the colours of the album with this key (its cover's, or the default theme's when it has none), or to
	// the default theme for an empty key: nothing playing.
	Q_INVOKABLE void follow(const QString &albumKey);
	// An album's colours without fading to them, for its open track list (PlayerWindow.album_paper_colors): a map of
	// background, text, highlight, accent and backgroundAccent, and the paper the track list is printed on with the
	// text on it (OpenAlbum.update_theme): paper and paperText.
	Q_INVOKABLE QVariantMap albumColors(const QString &albumKey);

signals:
	void colorsChanged();
	void settledBackgroundChanged();

private:
	ThemeColors colorsOf(const QString &albumKey);
	void show(const ThemeColors &colors);
	void step(double amount);
	void setSettledBackground(const QColor &color);

	ArtworkStore *m_artworks;
	QHash<QString, ThemeColors> m_albumColors;  // by album key; the default theme for covers without colours
	ThemeColors m_shown;
	ThemeColors m_start;
	ThemeColors m_target;
	QColor m_settledBackground;
	QVariantAnimation m_fade;
	int m_lastStepMs = 0;
};
