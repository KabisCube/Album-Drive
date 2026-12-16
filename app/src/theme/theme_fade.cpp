#include "theme_fade.h"

#include "library/album_list_model.h"
#include "theme/color_rules.h"

#include <cmath>

namespace {
// themes.NUMERIC_DEFAULTS['theme_fade_seconds'] (2.0), in milliseconds.
constexpr int kFadeMs = 2000;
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
	  m_settledBackground(kDefaultColors.background)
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

ThemeColors ThemeFade::colorsOf(const QString &albumKey)
{
	if (albumKey.isEmpty())
		return kDefaultColors;
	auto found = m_albumColors.constFind(albumKey);
	if (found == m_albumColors.constEnd())
		found = m_albumColors.insert(albumKey, artworkThemeColors(m_artworks->artwork(albumKey)).value_or(kDefaultColors));
	return *found;
}

void ThemeFade::follow(const QString &albumKey)
{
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
	// Cases keep the background shown now until the fade ends.
	setSettledBackground(m_shown.background);
	m_start = m_shown;
	m_lastStepMs = -kStepIntervalMs;
	m_fade.start();
}

QVariantMap ThemeFade::albumColors(const QString &albumKey)
{
	const ThemeColors colors = colorsOf(albumKey);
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
