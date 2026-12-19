#include "theme_fade.h"

#include "library/album_list_model.h"
#include "theme/color_rules.h"

#include <algorithm>
#include <cmath>

namespace {
// themes.NUMERIC_DEFAULTS['theme_fade_seconds'] (2.0), in milliseconds, and THEME_FADE_MAX_SECONDS.
constexpr int kFadeMs = 2000;
constexpr double kFadeMaxSeconds = 5.0;
constexpr double kMillisecondsPerSecond = 1000.0;
// PlayerWindow.theme_from_now_playing steps the fade at most this often on a desktop.
constexpr int kStepIntervalMs = 16;
constexpr int kPanelShade = 110;  // themes.PANEL_SHADE
constexpr int kWellShade = 100 + (kPanelShade - 100) / 2;  // themes.WELL_SHADE

// The default theme: the Python app's "Default light" (first_run.FIXED_THEMES['fixed_light'], as
// app_theme.simplify_color_settings leaves it): themeBackground, textColor, themeHighlight, themeAccent and
// themeBackgroundAccent. The Python app chose it when the system was in light mode; the rewrite starts with it
// always (the user's choice).
const ThemeColors kDefaultColors{QColor(0xee, 0xe4, 0xc4), QColor(0x81, 0x65, 0x55), QColor(0xda, 0x7d, 0x5d),
	QColor(0xd6, 0xc3, 0x99), QColor(0x97, 0x77, 0x4b)};

bool sameColors(const ThemeColors &one, const ThemeColors &other)
{
	return one.background == other.background && one.text == other.text && one.highlight == other.highlight
		&& one.accent == other.accent && one.backgroundAccent == other.backgroundAccent;
}

// The fade's step: round(a + (b - a) * amount) for each channel, rounding halves to even as Python's round() does.
QColor between(const QColor &from, const QColor &to, double amount)
{
	auto channel = [amount](int start, int end) { return int(std::nearbyint(start + (end - start) * amount)); };
	return QColor(channel(from.red(), to.red()), channel(from.green(), to.green()), channel(from.blue(), to.blue()));
}
}  // namespace

ThemeFade::ThemeFade(ArtworkStore *artworks, QObject *parent)
	: QObject(parent), m_artworks(artworks), m_shown(kDefaultColors), m_target(kDefaultColors),
	  m_settledBackground(kDefaultColors.background), m_saved(kDefaultColors)
{
	m_fade.setDuration(kFadeMs);
	m_fade.setStartValue(0.0);
	m_fade.setEndValue(1.0);
	m_fade.setEasingCurve(QEasingCurve::Linear);
	connect(&m_fade, &QVariantAnimation::valueChanged, this, [this](const QVariant &value) { step(value.toDouble()); });
	connect(&m_fade, &QVariantAnimation::finished, this, [this] { setSettledBackground(m_shown.background); });
}

QColor ThemeFade::background() const { return m_shown.background; }
QColor ThemeFade::text() const { return m_shown.text; }
QColor ThemeFade::highlight() const { return m_shown.highlight; }
QColor ThemeFade::accent() const { return m_shown.accent; }
QColor ThemeFade::backgroundAccent() const { return m_shown.backgroundAccent; }
QColor ThemeFade::panel() const { return m_shown.background.darker(kPanelShade); }
QColor ThemeFade::well() const { return m_shown.background.darker(kWellShade); }
QColor ThemeFade::settledBackground() const { return m_settledBackground; }

// PlayerWindow.album_track_theme_colors: the cover's colours in the theme brightness, whether the dynamic theme is
// on or not (the open album's track list takes them); the saved theme's for an album without them.
ThemeColors ThemeFade::artworkColorsOf(const QString &albumKey)
{
	if (albumKey.isEmpty())
		return m_saved;
	auto found = m_albumColors.constFind(albumKey);
	if (found == m_albumColors.constEnd())
		found = m_albumColors.insert(albumKey, artworkThemeColors(m_artworks->artwork(albumKey), m_mode));
	return found->value_or(m_saved);
}

// now_playing_theme_colors over saved_theme_colors.
ThemeColors ThemeFade::colorsOf(const QString &albumKey)
{
	return m_dynamic ? artworkColorsOf(albumKey) : m_saved;
}

ThemeColors ThemeFade::colorsFrom(const QVariantMap &colors, const ThemeColors &fallback)
{
	auto colorOf = [&colors](const char *name, const QColor &fallbackColor) {
		const QColor color(colors.value(QString::fromLatin1(name)).toString());
		// simplify_theme_colors keeps each colour only as its #rrggbb name.
		return color.isValid() ? QColor(color.name()) : fallbackColor;
	};
	return {colorOf("background", fallback.background), colorOf("text", fallback.text),
		colorOf("highlight", fallback.highlight), colorOf("accent", fallback.accent),
		colorOf("backgroundAccent", fallback.backgroundAccent)};
}

QVariantMap ThemeFade::shownColors() const
{
	return {{QStringLiteral("background"), m_shown.background.name()}, {QStringLiteral("text"), m_shown.text.name()},
		{QStringLiteral("highlight"), m_shown.highlight.name()}, {QStringLiteral("accent"), m_shown.accent.name()},
		{QStringLiteral("backgroundAccent"), m_shown.backgroundAccent.name()}};
}

void ThemeFade::showAtOnce(const QVariantMap &colors)
{
	m_fade.stop();
	m_target = colorsFrom(colors, m_shown);
	show(m_target);
	setSettledBackground(m_shown.background);
}

void ThemeFade::followAtOnce(const QString &albumKey)
{
	m_followed = albumKey;
	m_fade.stop();
	m_target = colorsOf(albumKey);
	show(m_target);
	setSettledBackground(m_shown.background);
}

void ThemeFade::configure(const QVariantMap &savedColors, bool dynamic, const QString &mode, double fadeSeconds)
{
	const ThemeColors saved = colorsFrom(savedColors, kDefaultColors);
	const ArtworkThemeMode themeMode = artworkThemeMode(mode);
	const int fadeMs = int(std::lround(std::clamp(fadeSeconds, 0.0, kFadeMaxSeconds) * kMillisecondsPerSecond));
	const bool changed = !sameColors(saved, m_saved) || dynamic != m_dynamic || themeMode != m_mode;
	if (themeMode != m_mode)
		m_albumColors.clear();
	m_saved = saved;
	m_dynamic = dynamic;
	m_mode = themeMode;
	m_fade.setDuration(fadeMs);
	// The first settings are the theme the window opens in (PlayerWindow.set_theme), not a change to fade to.
	if (!m_configured) {
		m_configured = true;
		m_fade.stop();
		m_target = colorsOf(m_followed);
		show(m_target);
		setSettledBackground(m_shown.background);
		return;
	}
	if (changed)
		follow(m_followed);
}

void ThemeFade::follow(const QString &albumKey)
{
	m_followed = albumKey;
	const ThemeColors target = colorsOf(albumKey);
	// An unchanged album must not restart a fade already under way.
	if (sameColors(target, m_target) && m_fade.state() == QAbstractAnimation::Running)
		return;
	m_fade.stop();
	m_target = target;
	if (sameColors(target, m_shown)) {
		setSettledBackground(m_shown.background);
		return;
	}
	// No fade: the colours change at once.
	if (m_fade.duration() == 0) {
		show(target);
		setSettledBackground(m_shown.background);
		return;
	}
	// Cases keep the background shown now until the fade ends.
	setSettledBackground(m_shown.background);
	m_start = m_shown;
	m_lastStepMs = -kStepIntervalMs;
	m_fade.start();
}

QVariantMap ThemeFade::albumColors(const QString &albumKey)
{
	const ThemeColors colors = artworkColorsOf(albumKey);
	// Paper in the album's own background is part of the album view, so it takes the darker base. Its text is the
	// album's own text colour, the one the folder list uses, rather than one swapped for contrast on the paper
	// (user-approved change from open_case.readable_paper_text).
	const QColor paper = colors.background.darker(kPanelShade);
	return {{QStringLiteral("background"), colors.background}, {QStringLiteral("text"), colors.text},
		{QStringLiteral("highlight"), colors.highlight}, {QStringLiteral("accent"), colors.accent},
		{QStringLiteral("backgroundAccent"), colors.backgroundAccent}, {QStringLiteral("paper"), paper}};
}

void ThemeFade::step(double amount)
{
	const int elapsed = m_fade.currentTime();
	if (amount < 1 && elapsed - m_lastStepMs < kStepIntervalMs)
		return;
	m_lastStepMs = elapsed;
	show({between(m_start.background, m_target.background, amount), between(m_start.text, m_target.text, amount),
		between(m_start.highlight, m_target.highlight, amount), between(m_start.accent, m_target.accent, amount),
		between(m_start.backgroundAccent, m_target.backgroundAccent, amount)});
}

void ThemeFade::show(const ThemeColors &colors)
{
	if (sameColors(colors, m_shown))
		return;
	m_shown = colors;
	emit colorsChanged();
}

void ThemeFade::setSettledBackground(const QColor &color)
{
	if (color == m_settledBackground)
		return;
	m_settledBackground = color;
	emit settledBackgroundChanged();
}
