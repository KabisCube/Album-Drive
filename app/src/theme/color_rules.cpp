#include "color_rules.h"

#include <algorithm>
#include <cmath>
#include <utility>

namespace {
constexpr double kLinearLimit = .04045;
constexpr double kLinearSlope = 12.92;
constexpr double kGammaOffset = .055;
constexpr double kGammaScale = 1.055;
constexpr double kGamma = 2.4;
constexpr double kRedWeight = .2126;
constexpr double kGreenWeight = .7152;
constexpr double kBlueWeight = .0722;
constexpr double kContrastFlare = .05;
constexpr double kDarkestComfortable = 16 / 255.0;
constexpr double kLightestComfortable = 244 / 255.0;
const QColor kSoftBlack(0x10, 0x10, 0x10);  // SOFT_BLACK
const QColor kSoftWhite(0xf4, 0xf4, 0xf4);  // SOFT_WHITE
constexpr double kColorfulSaturation = .12;
constexpr int kColorfulChroma = 12;
constexpr int kSearchSteps = 14;
constexpr double kPaletteOrderPenalty = .005;
constexpr double kPreferredPaperContrast = 4.5;
}  // namespace

void PythonSum::add(double value)
{
	if (!m_started) {
		m_high = value;
		m_started = true;
		return;
	}
	const double total = m_high + value;
	if (std::fabs(m_high) >= std::fabs(value))
		m_low += (m_high - total) + value;
	else
		m_low += (value - total) + m_high;
	m_high = total;
}

double PythonSum::result() const
{
	if (m_low != 0 && std::isfinite(m_low))
		return m_high + m_low;
	return m_high;
}

double relativeLuminance(const QColor &color)
{
	PythonSum total;
	const double channels[] = {double(color.redF()), double(color.greenF()), double(color.blueF())};
	const double weights[] = {kRedWeight, kGreenWeight, kBlueWeight};
	for (int index = 0; index < 3; ++index) {
		const double channel = channels[index];
		const double linear = channel <= kLinearLimit ? channel / kLinearSlope
			: std::pow((channel + kGammaOffset) / kGammaScale, kGamma);
		total.add(linear * weights[index]);
	}
	return total.result();
}

double colorContrast(const QColor &first, const QColor &second)
{
	const double one = relativeLuminance(first);
	const double other = relativeLuminance(second);
	return (std::max(one, other) + kContrastFlare) / (std::min(one, other) + kContrastFlare);
}

QColor comfortableColor(const QColor &value)
{
	QColor color = value;
	const double lightness = double(color.lightnessF());
	if (lightness < kDarkestComfortable || lightness > kLightestComfortable)
		color.setHslF(color.hslHueF(), color.hslSaturationF(),
			float(std::max(kDarkestComfortable, std::min(kLightestComfortable, lightness))), color.alphaF());
	return color;
}

QColor artworkTextColor(const QList<QColor> &backgrounds, const QList<QColor> &palette, double minimum)
{
	// Python passes both through their #rrggbb names, the palette made comfortable first, and drops repeats.
	QList<QColor> surfaces;
	for (const QColor &background : backgrounds)
		surfaces.append(QColor(background.name()));
	QList<QColor> originals;
	QList<QString> seen;
	for (const QColor &color : palette) {
		const QString name = comfortableColor(color).name();
		if (seen.contains(name))
			continue;
		seen.append(name);
		originals.append(QColor(name));
	}
	QList<QColor> colorful;
	for (const QColor &color : originals) {
		const int chroma = std::max({color.red(), color.green(), color.blue()}) - std::min({color.red(), color.green(), color.blue()});
		if (double(color.hslSaturationF()) >= kColorfulSaturation && chroma >= kColorfulChroma)
			colorful.append(color);
	}
	QList<QColor> colors = !colorful.isEmpty() ? colorful : !originals.isEmpty() ? originals : QList<QColor>{kSoftWhite, kSoftBlack};
	auto contrast = [&](const QColor &color) {
		double least = 0;
		bool first = true;
		for (const QColor &surface : surfaces) {
			const double value = colorContrast(surface, color);
			if (first || value < least) {
				least = value;
				first = false;
			}
		}
		return least;
	};
	for (const QColor &color : colors) {
		if (contrast(color) >= minimum)
			return QColor(color.name());
	}
	for (const QColor &color : originals) {
		if (contrast(color) >= minimum)
			return QColor(color.name());
	}
	if (!originals.isEmpty())
		colors = originals;
	std::pair<double, QString> best;
	bool found = false;
	for (qsizetype index = 0; index < colors.size(); ++index) {
		const QColor &color = colors.at(index);
		const float hue = color.hslHueF();
		const float saturation = color.hslSaturationF();
		const double start = double(color.lightnessF());
		for (double lightness : {kDarkestComfortable, kLightestComfortable}) {
			if (contrast(QColor::fromHslF(hue, saturation, float(lightness))) < minimum)
				continue;
			double low = 0;
			double high = 1;
			for (int step = 0; step < kSearchSteps; ++step) {
				const double amount = (low + high) / 2;
				const QColor candidate = QColor::fromHslF(hue, saturation, float(start + (lightness - start) * amount));
				if (contrast(QColor(candidate.name())) >= minimum)
					high = amount;
				else
					low = amount;
			}
			const QColor candidate = QColor::fromHslF(hue, saturation, float(start + (lightness - start) * high));
			const std::pair<double, QString> variant{std::fabs(double(candidate.lightnessF()) - start) + index * kPaletteOrderPenalty,
				candidate.name()};
			if (!found || variant < best) {
				best = variant;
				found = true;
			}
		}
	}
	if (found)
		return QColor(best.second);
	QList<QColor> extremes;
	for (const QColor &color : colors) {
		for (double lightness : {kDarkestComfortable, kLightestComfortable})
			extremes.append(QColor::fromHslF(color.hslHueF(), color.hslSaturationF(), float(lightness)));
	}
	extremes.append(kSoftBlack);
	extremes.append(kSoftWhite);
	QColor most = extremes.first();
	for (const QColor &color : extremes) {
		if (contrast(color) > contrast(most))
			most = color;
	}
	return QColor(most.name());
}

QColor readablePaperText(const QColor &background, const QColor &preferred)
{
	if (colorContrast(background, preferred) >= kPreferredPaperContrast)
		return preferred;
	return artworkTextColor({background}, {preferred});
}
