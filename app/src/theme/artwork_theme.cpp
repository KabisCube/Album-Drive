#include "artwork_theme.h"

#include "case/artwork_image.h"
#include "theme/color_rules.h"

#include <QHash>
#include <QImage>
#include <QList>

#include <algorithm>
#include <array>
#include <cmath>
#include <functional>
#include <map>
#include <tuple>

namespace {

// app_theme's constants, under their Python names in lower camel case.
constexpr double kLightnessLow = .24;   // LIGHTNESS_RANGE
constexpr double kLightnessHigh = .96;
constexpr double kMiddleLook = .5;
constexpr double kInventedLightLightness = .9;  // INVENTED_LIGHTNESS
constexpr double kInventedDarkLightness = .3;
constexpr int kCalmChroma = 48;
constexpr int kVividChroma = 24;
constexpr double kDistinct = .055;
constexpr double kInventedDistinct = .03;
constexpr double kColorful = .03;
constexpr double kTintGap = .06;
constexpr double kTintShare = .5;
constexpr double kMinimumShare = .001;
constexpr double kMajorityShare = .53;
constexpr double kDominantShare = .4;
constexpr double kMemberShare = .1;
constexpr double kColorfulDarkShare = .05;
constexpr double kPickShare = .0015;
constexpr double kSkinShare = .15;
constexpr int kSkinChroma = 110;
constexpr double kPeachLightness = .6;
constexpr int kPeachChroma = 135;
constexpr int kCoralChroma = 100;
constexpr double kSkinLightness = .35;  // skin_tone's lightness floor
constexpr double kTextContrast = 4;
constexpr double kPreferredTextContrast = 4.5;
constexpr double kButtonContrast = 1.1;
constexpr double kButtonAccentContrast = 1.5;
constexpr double kInkButtonContrast = 1.545;
constexpr double kInventedInkButtonContrast = 1.75;
constexpr double kInkBackgroundContrast = 1.1;
constexpr double kInkPanelContrast = 1.05;
constexpr int kPanelShade = 110;  // themes.PANEL_SHADE
constexpr double kDarkerTextLuminance = .18;  // pick_text: a background this luminous gets darker text shades
constexpr double kHalfMix = .5;

// cover_colors: the art is shrunk to this many pixels a side; colours are grouped by hue, lightness and spread.
constexpr int kSampleSide = 128;
constexpr int kOpaqueAlpha = 128;
constexpr int kGraySpread = 16;
constexpr int kHueGroups = 24;
constexpr int kLightnessGroups = 16;
constexpr int kSpreadStep = 48;
constexpr int kTopSpreadGroup = 3;

// skin_tone's hue limits, in degrees.
constexpr double kDegreesPerTurn = 360;
constexpr double kPeachHueLow = 20;
constexpr double kPeachHueHigh = 30;
constexpr double kCoralHueHigh = 10;
constexpr double kRedHueLow = 350;
constexpr double kSkinHueHigh = 28;
constexpr int kHueFamilies = 12;

// relative_luminance and perceived_lightness (color_rules and app_theme), and _oklab.
constexpr double kGammaOffset = .055;
constexpr double kGammaScale = 1.055;
constexpr double kGamma = 2.4;
constexpr double kLabEpsilon = .008856;
constexpr double kLabScale = 116;
constexpr double kLabOffset = 16;
constexpr double kLabPercent = 100;
constexpr double kLabLinearSlope = 9.033;
constexpr int kOklabLinearChannel = 10;
constexpr double kOklabLinearDivisor = 3294.6;
constexpr double kChannelMax = 255;
constexpr double kLiftFloor = 1.0 / 510;  // lifted: lightness is never taken as below this
constexpr double kLiftChannelFloor = .5;
constexpr double kClampSaturationFloor = .001;
constexpr double kQuarter = 4;  // newness rounds down to quarters

// Python's round() of a float: halves go to the even neighbour, as nearbyint does in the default rounding mode.
int pythonRound(double value)
{
	return int(std::nearbyint(value));
}

// Python's % for an int divisor above zero: never negative.
int pythonModulo(int value, int divisor)
{
	const int rest = value % divisor;
	return rest < 0 ? rest + divisor : rest;
}

// colorsys.rgb_to_hls (Python 3.14), only the hue and lightness.
void rgbToHueLightness(double red, double green, double blue, double &hue, double &lightness)
{
	const double maxc = std::max({red, green, blue});
	const double minc = std::min({red, green, blue});
	const double sumc = maxc + minc;
	const double rangec = maxc - minc;
	lightness = sumc / 2.0;
	if (minc == maxc) {
		hue = 0.0;
		return;
	}
	const double rc = (maxc - red) / rangec;
	const double gc = (maxc - green) / rangec;
	const double bc = (maxc - blue) / rangec;
	double turn;
	if (red == maxc)
		turn = bc - gc;
	else if (green == maxc)
		turn = 2.0 + rc - bc;
	else
		turn = 4.0 + gc - rc;
	// Python's float % 1.0: fmod, moved into [0, 1) for a negative remainder, and +0.0 for none.
	double rest = std::fmod(turn / 6.0, 1.0);
	if (rest != 0) {
		if (rest < 0)
			rest += 1.0;
	} else {
		rest = 0.0;
	}
	hue = rest;
}

// QColor's float getters, widened as Python sees them.
double lightnessOf(const QColor &color) { return double(color.lightnessF()); }
double hslHueOf(const QColor &color) { return double(color.hslHueF()); }

struct Hsl
{
	double hue;
	double saturation;
	double lightness;
};
Hsl hslOf(const QColor &color)
{
	float hue, saturation, lightness;
	color.getHslF(&hue, &saturation, &lightness);
	return {double(hue), double(saturation), double(lightness)};
}

struct CoverColor
{
	QColor color;
	double share;
};
using Cover = QList<CoverColor>;
using Colors = QList<QColor>;

struct Bounds
{
	double low;
	double high;
};
constexpr Bounds kLightnessRange{kLightnessLow, kLightnessHigh};

// The first entry with the greatest key, as Python's max(key=...) gives; keys compare as tuples do.
template <typename Entry, typename KeyFunction>
const Entry *firstMax(const QList<Entry> &entries, KeyFunction key)
{
	const Entry *best = nullptr;
	decltype(key(entries.first())) bestKey{};
	for (const Entry &entry : entries) {
		auto entryKey = key(entry);
		if (best == nullptr || bestKey < entryKey) {
			best = &entry;
			bestKey = entryKey;
		}
	}
	return best;
}

// The first entry with the least key, as Python's min(key=...) gives.
template <typename Entry, typename KeyFunction>
const Entry *firstMin(const QList<Entry> &entries, KeyFunction key)
{
	const Entry *best = nullptr;
	decltype(key(entries.first())) bestKey{};
	for (const Entry &entry : entries) {
		auto entryKey = key(entry);
		if (best == nullptr || entryKey < bestKey) {
			best = &entry;
			bestKey = entryKey;
		}
	}
	return best;
}

// --- app_theme helpers ---

int chroma(const QColor &color)
{
	return std::max({color.red(), color.green(), color.blue()}) - std::min({color.red(), color.green(), color.blue()});
}

int hueFamily(const QColor &color)
{
	return pythonModulo(pythonRound(hslHueOf(color) * kHueFamilies), kHueFamilies);
}

QColor shade(double hue, double saturation, double lightness)
{
	return QColor(QColor::fromHslF(float(std::max(0.0, hue)), float(saturation), float(lightness)).name());
}

QColor mixed(const QColor &first, const QColor &second, double amount)
{
	auto channel = [amount](int from, int to) { return pythonRound(from + (to - from) * amount); };
	return QColor(channel(first.red(), second.red()), channel(first.green(), second.green()),
		channel(first.blue(), second.blue()));
}

Colors mixes(const QColor &first, const QColor &second, const QList<double> &amounts)
{
	Colors result;
	for (double amount : amounts)
		result.append(mixed(first, second, amount));
	return result;
}

// BUTTON_MIX and INK_MIX.
QList<double> buttonMix()
{
	QList<double> amounts;
	for (int step = 40; step <= 80; ++step)
		amounts.append(step / 100.0);
	for (int step = 39; step >= 10; --step)
		amounts.append(step / 100.0);
	return amounts;
}
QList<double> inkMix()
{
	QList<double> amounts;
	for (int step = 2; step <= 100; ++step)
		amounts.append(step / 100.0);
	return amounts;
}

struct Lab
{
	double lightness;
	double a;
	double b;
};

Lab oklab(const QColor &color)
{
	auto linear = [](int channel) {
		return channel <= kOklabLinearChannel ? channel / kOklabLinearDivisor
			: std::pow((channel / kChannelMax + kGammaOffset) / kGammaScale, kGamma);
	};
	const double red = linear(color.red());
	const double green = linear(color.green());
	const double blue = linear(color.blue());
	const double third = 1.0 / 3;
	const double longCone = std::pow(.4122214708 * red + .5363325363 * green + .0514459929 * blue, third);
	const double mediumCone = std::pow(.2119034982 * red + .6806995451 * green + .1073969566 * blue, third);
	const double shortCone = std::pow(.0883024619 * red + .2817188376 * green + .6299787005 * blue, third);
	return {.2104542553 * longCone + .7936177850 * mediumCone - .0040720468 * shortCone,
		1.9779984951 * longCone - 2.4285922050 * mediumCone + .4505937099 * shortCone,
		.0259040371 * longCone + .7827717662 * mediumCone - .8086757660 * shortCone};
}

double distance(const QColor &first, const QColor &second)
{
	const Lab one = oklab(first);
	const Lab other = oklab(second);
	PythonSum total;
	total.add(std::pow(one.lightness - other.lightness, 2));
	total.add(std::pow(one.a - other.a, 2));
	total.add(std::pow(one.b - other.b, 2));
	return std::pow(total.result(), .5);
}

double colorfulness(const QColor &color)
{
	const Lab lab = oklab(color);
	return std::pow(lab.a * lab.a + lab.b * lab.b, .5);
}

double tintDistance(const QColor &first, const QColor &second)
{
	const Lab one = oklab(first);
	const Lab other = oklab(second);
	return std::pow(std::pow(one.a - other.a, 2) + std::pow(one.b - other.b, 2), .5);
}

double perceivedLightness(const QColor &color)
{
	const double luminance = relativeLuminance(color);
	return luminance > kLabEpsilon ? (kLabScale * std::pow(luminance, 1.0 / 3) - kLabOffset) / kLabPercent
		: kLabLinearSlope * luminance;
}

bool apart(const QColor &color, const Colors &picked, double gap = kDistinct)
{
	return std::all_of(picked.begin(), picked.end(), [&](const QColor &other) { return distance(color, other) >= gap; });
}

double newness(const QColor &color, const Colors &picked)
{
	const double strength = colorfulness(color);
	if (strength < kColorful)
		return .5;
	double nearest = 1;
	bool first = true;
	for (const QColor &other : picked) {
		const double value = tintDistance(color, other) / std::max(kTintGap, kTintShare * std::min(strength, colorfulness(other)));
		if (first || value < nearest) {
			nearest = value;
			first = false;
		}
	}
	return int(std::min(1.0, nearest) * kQuarter) / kQuarter;
}

bool newHue(const QColor &color, const Colors &picked)
{
	return newness(color, picked) >= 1;
}

bool usable(const QColor &color, Bounds bounds = kLightnessRange)
{
	const double lightness = lightnessOf(color);
	return bounds.low <= lightness && lightness <= bounds.high;
}

QColor clamped(const QColor &color, Bounds bounds = kLightnessRange)
{
	const Hsl hsl = hslOf(color);
	const double level = std::min(bounds.high, std::max(bounds.low, hsl.lightness));
	if (level == hsl.lightness)
		return color;
	return shade(hsl.hue, std::min(1.0, chroma(color) / kChannelMax / std::max(kClampSaturationFloor, 1 - std::fabs(2 * level - 1))), level);
}

QColor lifted(const QColor &color, Bounds bounds = kLightnessRange)
{
	const double lightness = lightnessOf(color);
	const double level = std::min(bounds.high, std::max(bounds.low, lightness));
	if (level == lightness)
		return color;
	const double scale = level / std::max(lightness, kLiftFloor);
	auto channel = [scale](int value) { return std::min(255, pythonRound(std::max(double(value), kLiftChannelFloor) * scale)); };
	return QColor(channel(color.red()), channel(color.green()), channel(color.blue()));
}

double totalShare(const Cover &entries)
{
	PythonSum total;
	for (const CoverColor &entry : entries)
		total.add(entry.share);
	return total.result();
}

// --- cover_colors and skin ---

// Pillow's resize((128, 128), NEAREST): each output pixel takes the source pixel its centre falls in, the centres
// stepping by a running total (ImagingScaleAffine in libImaging/Geometry.c).
std::array<int, kSampleSide> nearestSources(int sourceSize)
{
	std::array<int, kSampleSide> sources{};
	const double step = double(sourceSize) / kSampleSide;
	double at = 0.0 + step * 0.5;
	for (int index = 0; index < kSampleSide; ++index) {
		sources[index] = at < 0.0 ? -1 : int(at);
		at += step;
	}
	return sources;
}

Cover coverColors(const QByteArray &artwork)
{
	QImage image = decodeArtwork(artwork);
	if (image.isNull())
		return {};
	image = image.convertToFormat(QImage::Format_RGBA8888);
	const auto columns = nearestSources(image.width());
	const auto rows = nearestSources(image.height());

	struct Group
	{
		qint64 red = 0;
		qint64 green = 0;
		qint64 blue = 0;
		int count = 0;
	};
	using GroupKey = std::tuple<int, int, int>;
	QList<Group> groups;  // in the order Python's dict keeps: first seen first
	std::map<GroupKey, int> groupIndexes;
	int pixelCount = 0;
	for (int row : rows) {
		const uchar *line = image.constScanLine(row);
		for (int column : columns) {
			const uchar *pixel = line + column * 4;
			if (pixel[3] < kOpaqueAlpha)
				continue;
			++pixelCount;
			const int red = pixel[0];
			const int green = pixel[1];
			const int blue = pixel[2];
			double hue, lightness;
			rgbToHueLightness(red / kChannelMax, green / kChannelMax, blue / kChannelMax, hue, lightness);
			const int spread = std::max({red, green, blue}) - std::min({red, green, blue});
			const GroupKey key{spread < kGraySpread ? -1 : int(hue * kHueGroups), int(lightness * kLightnessGroups),
				std::min(spread / kSpreadStep, kTopSpreadGroup)};
			auto found = groupIndexes.find(key);
			if (found == groupIndexes.end()) {
				found = groupIndexes.emplace(key, int(groups.size())).first;
				groups.append(Group{});
			}
			Group &group = groups[found->second];
			group.red += red;
			group.green += green;
			group.blue += blue;
			++group.count;
		}
	}
	Cover cover;
	for (const Group &group : groups) {
		if (group.count < pixelCount * kMinimumShare)
			continue;
		const double count = group.count;
		cover.append({QColor(pythonRound(group.red / count), pythonRound(group.green / count), pythonRound(group.blue / count)),
			group.count / double(pixelCount)});
	}
	std::stable_sort(cover.begin(), cover.end(), [](const CoverColor &one, const CoverColor &other) { return one.share > other.share; });
	return cover;
}

bool skinTone(const QColor &color)
{
	const double hue = hslHueOf(color) * kDegreesPerTurn;
	const int colorChroma = chroma(color);
	const double lightness = lightnessOf(color);
	if (kPeachHueLow <= hue && hue <= kPeachHueHigh && kVividChroma <= colorChroma && colorChroma <= kPeachChroma
		&& lightness >= kPeachLightness)
		return true;
	// Bright coral pinks are redder and stronger than skin.
	if ((hue < kCoralHueHigh || hue >= kRedHueLow) && colorChroma >= kCoralChroma && lightness >= kPeachLightness)
		return false;
	return (hue <= kSkinHueHigh || hue >= kRedHueLow) && kVividChroma <= colorChroma && colorChroma <= kSkinChroma
		&& lightness >= kSkinLightness;
}

Cover withoutRareSkin(const Cover &cover)
{
	Cover skin, rest;
	for (const CoverColor &entry : cover)
		(skinTone(entry.color) ? skin : rest).append(entry);
	return totalShare(skin) >= kSkinShare ? cover : rest;
}

// --- background ---

enum class Side { Light, Dark };

bool inHalf(const QColor &color, Side side)
{
	return side == Side::Light ? lightnessOf(color) >= .5 : lightnessOf(color) <= .5;
}

bool looksOnSide(double looks, Side side)
{
	return side == Side::Light ? looks >= kMiddleLook : looks < kMiddleLook;
}

// side_groups: a dict keyed by hue family (-1 for grays), in first-seen order.
QList<Cover> sideGroups(const Cover &cover, Side side, QList<int> *keys = nullptr)
{
	QList<Cover> groups;
	QList<int> groupKeys;
	for (const CoverColor &entry : cover) {
		if (!looksOnSide(perceivedLightness(entry.color), side))
			continue;
		const int key = chroma(entry.color) < kVividChroma ? -1 : hueFamily(entry.color);
		const qsizetype at = groupKeys.indexOf(key);
		if (at < 0) {
			groupKeys.append(key);
			groups.append(Cover{entry});
		} else {
			groups[at].append(entry);
		}
	}
	if (keys != nullptr)
		*keys = groupKeys;
	return groups;
}

Cover majority(const Cover &cover, Side side)
{
	const QList<Cover> groups = sideGroups(cover, side);
	const Cover *members = firstMax(groups, [](const Cover &group) { return totalShare(group); });
	if (members == nullptr)
		return {};
	return totalShare(*members) >= kMajorityShare ? *members : Cover{};
}

Side themeSide(const Cover &cover, ArtworkThemeMode mode)
{
	if (mode == ArtworkThemeMode::Light)
		return Side::Light;
	if (mode == ArtworkThemeMode::Dark)
		return Side::Dark;
	for (Side side : {Side::Light, Side::Dark}) {
		if (!majority(cover, side).isEmpty())
			return side;
	}
	return lightnessOf(cover.first().color) >= .5 ? Side::Light : Side::Dark;
}

QColor groupBackground(const Cover &members, Bounds bounds)
{
	const CoverColor &top = members.first();
	if (usable(top.color, bounds))
		return top.color;
	for (const CoverColor &entry : members) {
		if (usable(entry.color, bounds) && entry.share >= top.share * kMemberShare)
			return entry.color;
	}
	return lifted(top.color, bounds);
}

std::optional<QColor> majorityBackground(const Cover &cover, Side side, Bounds bounds)
{
	const Cover members = majority(cover, side);
	if (members.isEmpty())
		return std::nullopt;
	return groupBackground(members, bounds);
}

std::optional<QColor> dominantBackground(const Cover &cover, Side side, Bounds bounds)
{
	const CoverColor &dominant = cover.first();
	if (dominant.share >= kDominantShare && usable(dominant.color, bounds) && inHalf(dominant.color, side))
		return dominant.color;
	QList<Cover> families;
	QList<int> familyKeys;
	for (const CoverColor &entry : cover) {
		if (chroma(entry.color) < kVividChroma)
			continue;
		const int key = hueFamily(entry.color);
		const qsizetype at = familyKeys.indexOf(key);
		if (at < 0) {
			familyKeys.append(key);
			families.append(Cover{entry});
		} else {
			families[at].append(entry);
		}
	}
	const Cover *family = firstMax(families, [](const Cover &group) { return totalShare(group); });
	if (family == nullptr)
		return std::nullopt;
	const double total = totalShare(*family);
	if (total < kDominantShare)
		return std::nullopt;
	PythonSum weighted;
	for (const CoverColor &entry : *family)
		weighted.add(perceivedLightness(entry.color) * entry.share);
	const double looks = weighted.result() / total;
	const QColor color = clamped(family->first().color, bounds);
	if (looksOnSide(looks, side) && inHalf(color, side))
		return color;
	return std::nullopt;
}

std::optional<QColor> votedBackground(const Cover &cover, Side side, Bounds bounds)
{
	QList<int> keys;
	const QList<Cover> groups = sideGroups(cover, side, &keys);
	if (groups.isEmpty())
		return std::nullopt;
	Cover members = *firstMax(groups, [](const Cover &group) { return totalShare(group); });
	QList<Cover> colorfulGroups;
	for (qsizetype index = 0; index < groups.size(); ++index) {
		if (keys.at(index) >= 0)
			colorfulGroups.append(groups.at(index));
	}
	const Cover *colorful = firstMax(colorfulGroups, [](const Cover &group) { return totalShare(group); });
	if (side == Side::Dark && colorful != nullptr && totalShare(*colorful) >= kColorfulDarkShare)
		members = *colorful;
	return groupBackground(members, bounds);
}

QColor inventedBackground(const Cover &cover, Side side, Bounds bounds)
{
	const CoverColor *extreme = firstMax(cover, [side](const CoverColor &entry) {
		return side == Side::Light ? lightnessOf(entry.color) : -lightnessOf(entry.color);
	});
	const Hsl hsl = hslOf(extreme->color);
	return clamped(shade(hsl.hue, hsl.saturation, side == Side::Light ? kInventedLightLightness : kInventedDarkLightness), bounds);
}

QColor pickBackground(const Cover &cover, Side side)
{
	const double darkestBackground = lightnessOf(QColor(QStringLiteral("#2b0200")));      // DARKEST_BACKGROUND
	const double darkestGrayBackground = lightnessOf(QColor(QStringLiteral("#1f1f1f")));  // DARKEST_GRAY_BACKGROUND
	const Bounds bounds = side == Side::Dark ? Bounds{darkestBackground, kLightnessHigh} : kLightnessRange;
	std::optional<QColor> background = majorityBackground(cover, side, bounds);
	if (!background)
		background = dominantBackground(cover, side, bounds);
	if (!background)
		background = votedBackground(cover, side, bounds);
	if (!background)
		background = inventedBackground(cover, side, bounds);
	if (chroma(*background) < kVividChroma && lightnessOf(*background) < darkestGrayBackground)
		return lifted(*background, {darkestGrayBackground, kLightnessHigh});
	return *background;
}

// --- text, accent, button, background accent ---

QColor pickText(const Cover &cover, const QColor &background)
{
	auto reads = [&](const QColor &color, double minimum = kTextContrast) { return colorContrast(background, color) >= minimum; };
	auto calm = [](const QColor &color) { return chroma(color) <= kCalmChroma; };
	auto muted = [](const QColor &color) { return chroma(color) <= 2 * kCalmChroma; };

	Colors colors;
	for (const CoverColor &entry : cover)
		colors.append(entry.color);
	struct Tier
	{
		bool calmOnly;
		bool inside;
		double minimum;
	};
	const Tier tiers[] = {{true, true, kPreferredTextContrast}, {true, true, kTextContrast}, {true, false, kTextContrast},
		{false, true, kTextContrast}, {false, false, kTextContrast}};
	for (const Tier &tier : tiers) {
		Colors found;
		for (const QColor &color : colors) {
			const bool quiet = tier.calmOnly ? calm(color) : muted(color);
			if (quiet && (usable(color) || !tier.inside) && reads(clamped(color), tier.minimum))
				found.append(color);
		}
		if (!found.isEmpty())
			return clamped(tier.calmOnly ? found.first() : *firstMin(found, [](const QColor &color) { return chroma(color); }));
	}
	Colors beyond;
	for (const QColor &color : colors) {
		if (muted(color) && reads(color))
			beyond.append(color);
	}
	if (!beyond.isEmpty()) {
		const QColor color = *firstMin(beyond, [&](const QColor &option) {
			return std::make_tuple(!calm(option), -colorContrast(background, option));
		});
		const Hsl hsl = hslOf(color);
		const double target = lightnessOf(clamped(color));
		for (int step = 0; step <= 100; ++step) {
			const QColor candidate = shade(hsl.hue, hsl.saturation, target + (hsl.lightness - target) * step / 100);
			if (reads(candidate, kPreferredTextContrast))
				return candidate;
		}
		return color;
	}
	if (chroma(background) < kVividChroma) {
		Colors vivid;
		for (const QColor &color : colors) {
			if (usable(color) && reads(color))
				vivid.append(color);
		}
		if (!vivid.isEmpty())
			return *firstMax(vivid, [&](const QColor &option) { return colorContrast(background, option); });
	}
	const Hsl hsl = hslOf(background);
	const bool darker = relativeLuminance(background) >= kDarkerTextLuminance;
	Colors shades;
	if (darker) {
		for (int step = 50; step >= 0; --step)
			shades.append(shade(hsl.hue, hsl.saturation, step / 100.0));
	} else {
		for (int step = 50; step <= 100; ++step)
			shades.append(shade(hsl.hue, hsl.saturation, step / 100.0));
	}
	Colors readable;
	for (const QColor &color : shades) {
		if (reads(color))
			readable.append(color);
	}
	for (const QColor &color : readable) {
		if (usable(color))
			return color;
	}
	return readable.isEmpty() ? shades.last() : readable.first();
}

QColor pickAccent(const Cover &cover, const QColor &background, const QColor &text)
{
	const Colors picked{background, text};
	Cover fits;
	for (const CoverColor &entry : cover) {
		if (usable(entry.color) && apart(entry.color, picked))
			fits.append(entry);
	}
	if (!fits.isEmpty()) {
		return firstMax(fits, [&](const CoverColor &entry) {
			const int entryChroma = chroma(entry.color);
			return std::make_tuple(newHue(entry.color, picked), (entryChroma * entryChroma) * std::pow(entry.share, .25));
		})->color;
	}
	for (const QColor &color : mixes(background, text, buttonMix())) {
		if (apart(color, picked, kInventedDistinct))
			return color;
	}
	return mixed(background, text, kHalfMix);
}

QColor pickButton(const Cover &cover, const QColor &background, const QColor &text, const QColor &accent)
{
	const Colors picked{background, text, accent};
	auto fits = [&](const QColor &color, bool invented) {
		return apart(color, picked, invented ? kInventedDistinct : kDistinct)
			&& colorContrast(background, color) >= kButtonContrast && colorContrast(accent, color) >= kButtonAccentContrast;
	};
	Colors found;
	for (const CoverColor &entry : cover) {
		if (entry.share >= kPickShare && usable(entry.color) && fits(entry.color, false))
			found.append(entry.color);
	}
	if (!found.isEmpty())
		return *firstMax(found, [&](const QColor &color) { return std::make_tuple(newHue(color, picked), newness(color, picked)); });
	for (const QColor &color : mixes(background, text, buttonMix())) {
		if (fits(color, true))
			return color;
	}
	return mixed(background, text, kHalfMix);
}

QColor pickBackgroundAccent(const Cover &cover, const QColor &background, const QColor &text, const QColor &accent,
	const QColor &button)
{
	const Colors picked{background, text, accent, button};
	const QColor panel = background.darker(kPanelShade);
	const bool realButton = std::any_of(cover.begin(), cover.end(), [&](const CoverColor &entry) { return entry.color == button; });
	auto fits = [&](const QColor &color, bool invented) {
		const double contrast = invented || !realButton ? kInventedInkButtonContrast : kInkButtonContrast;
		return apart(color, picked, invented ? kInventedDistinct : kDistinct) && colorContrast(button, color) >= contrast
			&& colorContrast(background, color) >= kInkBackgroundContrast && colorContrast(panel, color) >= kInkPanelContrast;
	};
	Colors found;
	for (const CoverColor &entry : cover) {
		if (entry.share >= kPickShare && usable(entry.color) && fits(entry.color, false))
			found.append(entry.color);
	}
	auto between = [&](const QColor &toward) {
		const double one = lightnessOf(background);
		const double other = lightnessOf(toward);
		const double low = std::min(one, other);
		const double high = std::max(one, other);
		Colors inside;
		for (const QColor &color : found) {
			if (low <= lightnessOf(color) && lightnessOf(color) <= high)
				inside.append(color);
		}
		return inside;
	};
	Colors inside = between(button);
	if (!inside.isEmpty()) {
		return *firstMax(inside, [&](const QColor &color) {
			return std::make_tuple(newHue(color, picked), newness(color, picked), colorContrast(button, color));
		});
	}
	// The cover is sorted by share, so the first of equals is the most common.
	inside = between(text);
	if (!inside.isEmpty())
		return *firstMax(inside, [&](const QColor &color) { return newHue(color, picked); });
	if (!found.isEmpty() && chroma(background) < kVividChroma && chroma(text) > 2 * kCalmChroma)
		return *firstMax(found, [&](const QColor &color) { return std::make_tuple(newHue(color, picked), colorContrast(button, color)); });
	for (const QColor &toward : {button, text}) {
		for (const QColor &color : mixes(background, toward, inkMix())) {
			if (fits(color, true))
				return color;
		}
	}
	if (!found.isEmpty())
		return *firstMax(found, [&](const QColor &color) { return newHue(color, picked); });
	Colors spread;
	for (const QColor &color : mixes(background, text, inkMix())) {
		if (apart(color, picked, kInventedDistinct))
			spread.append(color);
	}
	if (spread.isEmpty())
		return mixed(background, text, kHalfMix);
	return *firstMax(spread, [&](const QColor &color) { return colorContrast(button, color); });
}

}  // namespace

ArtworkThemeMode artworkThemeMode(const QString &value)
{
	if (value == QStringLiteral("light"))
		return ArtworkThemeMode::Light;
	if (value == QStringLiteral("dark"))
		return ArtworkThemeMode::Dark;
	return ArtworkThemeMode::Any;
}

std::optional<ThemeColors> artworkThemeColors(const QByteArray &artwork, ArtworkThemeMode mode)
{
	const Cover cover = artwork.isEmpty() ? Cover{} : withoutRareSkin(coverColors(artwork));
	if (cover.isEmpty())
		return std::nullopt;
	const Side side = themeSide(cover, mode);
	const QColor background = pickBackground(cover, side);
	const QColor text = pickText(cover, background);
	const QColor accent = pickAccent(cover, background, text);
	const QColor button = pickButton(cover, background, text, accent);
	const QColor ink = pickBackgroundAccent(cover, background, text, accent, button);
	// simplify_theme_colors keeps each colour only as its #rrggbb name.
	auto named = [](const QColor &color) { return QColor(color.name()); };
	return ThemeColors{named(background), named(text), named(accent), named(button), named(ink)};
}
