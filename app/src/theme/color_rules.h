// color_rules: contrast between colours, and text colours that read on a background. Ported exactly from the Python
// app (Python's float sum and rounding included); checked by tools/check_color_rules.py.
#pragma once

#include <QColor>
#include <QList>

// color_rules.relative_luminance and color_contrast (the WCAG contrast ratio, 1 to 21).
double relativeLuminance(const QColor &color);
double colorContrast(const QColor &first, const QColor &second);

// color_rules.comfortable_color: lightness kept between 16 and 244 of 255.
QColor comfortableColor(const QColor &color);

// color_rules.artwork_text_color: the first palette colour that reads on every background, or the palette colour
// that needs the least change to.
QColor artworkTextColor(const QList<QColor> &backgrounds, const QList<QColor> &palette, double minimum = 4.6);

// open_case.readable_paper_text without a palette: preferred when it reads on background, else the nearest that does.
QColor readablePaperText(const QColor &background, const QColor &preferred);

// Python's float sum() (3.12 and later), which compensates for rounding as it goes (Neumaier's method): a plain
// running total gives a different last bit for about half of all lists.
class PythonSum
{
public:
	void add(double value);
	double result() const;

private:
	double m_high = 0;
	double m_low = 0;
	bool m_started = false;
};
