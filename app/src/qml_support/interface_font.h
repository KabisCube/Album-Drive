// The application font (main.load_app_font and apply_settings' interface_font, font_support.configure_font_rendering
// and font_families): every Text inherits from it what it does not set itself, as each widget did in the Python app.
// Its style strategy merges by context: a text with a character the font lacks is drawn wholly in a font that has
// them all (for Album Round, its bundled rounded CJK fallback), and Album Round is drawn unhinted.
#pragma once

#include <QObject>
#include <QStringList>

class InterfaceFont : public QObject
{
	Q_OBJECT

public:
	// roundFallbacks: the families Album Round falls back to (font_support.load_round_fallbacks).
	explicit InterfaceFont(const QStringList &roundFallbacks, QObject *parent = nullptr);
	// The interface font's family. Its weight stays the default, unlike Python's (bold for the bundled font): every
	// Text sets its own (Theme.interfaceBold), and a bold application font would thicken a regular-only font (a
	// marker font) in a Text that asks for no weight.
	Q_INVOKABLE void apply(const QString &family);

private:
	QStringList m_roundFallbacks;
};
