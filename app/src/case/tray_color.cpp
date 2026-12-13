#include "tray_color.h"

#include "artwork_image.h"

#include <QVector>
#include <algorithm>
#include <array>
#include <cmath>

namespace {

// Pillow's libImaging/Resample.c
constexpr int kPrecisionBits = 32 - 8 - 2;
constexpr double kBicubicA = -0.5;
constexpr double kBicubicSupport = 2.0;
constexpr int kChannels = 4;

// case_shell.artwork_tray_color
constexpr int kSampleSide = 48;
constexpr int kHueBins = 24;
constexpr int kOpaqueAlpha = 128;          // pixels with less alpha are ignored
constexpr int kNeutralChannelSpread = 22;  // max - min channel below this is neutral
constexpr double kNeutralSaturation = 0.18;
constexpr double kVividSaturation = 0.55;
constexpr double kVividValue = 0.3;
constexpr double kLeastNeutralShare = 0.3;
constexpr double kLeastVividShare = 0.025;
constexpr double kMostVividShare = 0.65;
constexpr double kMostMutedShare = 0.15;    // colours that are neither neutral nor vivid
constexpr int kNeighbourBins = 1;           // a hue peak counts its bin and one on each side
constexpr int kSeparateHueBins = 2;         // a second hue must be more than this many bins from the peak
constexpr double kLeastPrimaryShare = 0.68;
constexpr double kLeastTwoHueShare = 0.94;
constexpr double kInkHueReach = 1.5 / kHueBins;
constexpr double kLeastTrayLightness = 0.3;
constexpr double kMostTrayLightness = 0.58;

double bicubic(double x)
{
	if (x < 0.0)
		x = -x;
	if (x < 1.0)
		return ((kBicubicA + 2.0) * x - (kBicubicA + 3.0)) * x * x + 1;
	if (x < 2.0)
		return (((x - 5) * x + 8) * x - 4) * kBicubicA;
	return 0.0;
}

struct Coefficients {
	int size = 0;                // coefficients per output pixel
	QVector<int> bounds;         // first input pixel and count, per output pixel
	QVector<int> weights;        // fixed point, size per output pixel
};

// precompute_coeffs and normalize_coeffs_8bpc, with in0 = 0 and in1 = inSize (no box).
Coefficients coefficients(int inSize, int outSize)
{
	const float in0 = 0.0f;
	const float in1 = float(inSize);
	double filterScale = double(in1 - in0) / outSize;
	const double scale = filterScale;
	if (filterScale < 1.0)
		filterScale = 1.0;
	const double support = kBicubicSupport * filterScale;
	Coefficients result;
	result.size = int(std::ceil(support)) * 2 + 1;
	result.bounds.resize(outSize * 2);
	result.weights.resize(outSize * result.size);
	QVector<double> weights(result.size);
	const double inverseFilterScale = 1.0 / filterScale;
	for (int out = 0; out < outSize; ++out) {
		const double center = in0 + (out + 0.5) * scale;
		double total = 0.0;
		int first = int(center - support + 0.5);
		if (first < 0)
			first = 0;
		int last = int(center + support + 0.5);
		if (last > inSize)
			last = inSize;
		const int count = last - first;
		int index = 0;
		for (; index < count; ++index) {
			const double weight = bicubic((index + first - center + 0.5) * inverseFilterScale);
			weights[index] = weight;
			total += weight;
		}
		if (total != 0.0) {
			for (index = 0; index < count; ++index)
				weights[index] /= total;
		}
		for (; index < result.size; ++index)
			weights[index] = 0;
		for (index = 0; index < result.size; ++index) {
			const double scaled = weights[index] * (1 << kPrecisionBits);
			result.weights[out * result.size + index] = weights[index] < 0 ? int(-0.5 + scaled) : int(0.5 + scaled);
		}
		result.bounds[out * 2] = first;
		result.bounds[out * 2 + 1] = count;
	}
	return result;
}

uint8_t clip8(int value)
{
	// The lookup table in Resample.c: the shifted sum clamped to 0..255.
	const int shifted = value >> kPrecisionBits;
	return uint8_t(std::clamp(shifted, 0, 255));
}

// The 8-bit passes, 4 bands: each output channel starts at half a unit and adds input * weight.
QImage horizontalPass(const QImage &input, int width, int firstRow, int rowCount, const Coefficients &taps)
{
	QImage output(width, rowCount, QImage::Format_RGBA8888);
	for (int row = 0; row < rowCount; ++row) {
		const uchar *in = input.constScanLine(row + firstRow);
		uchar *out = output.scanLine(row);
		for (int column = 0; column < width; ++column) {
			const int first = taps.bounds[column * 2];
			const int count = taps.bounds[column * 2 + 1];
			const int *weight = taps.weights.constData() + column * taps.size;
			for (int channel = 0; channel < kChannels; ++channel) {
				int sum = 1 << (kPrecisionBits - 1);
				for (int tap = 0; tap < count; ++tap)
					sum += in[(tap + first) * kChannels + channel] * weight[tap];
				out[column * kChannels + channel] = clip8(sum);
			}
		}
	}
	return output;
}

QImage verticalPass(const QImage &input, int height, const QVector<int> &shiftedBounds, const Coefficients &taps)
{
	QImage output(input.width(), height, QImage::Format_RGBA8888);
	for (int row = 0; row < height; ++row) {
		const int first = shiftedBounds[row * 2];
		const int count = shiftedBounds[row * 2 + 1];
		const int *weight = taps.weights.constData() + row * taps.size;
		uchar *out = output.scanLine(row);
		for (int column = 0; column < input.width(); ++column) {
			for (int channel = 0; channel < kChannels; ++channel) {
				int sum = 1 << (kPrecisionBits - 1);
				for (int tap = 0; tap < count; ++tap)
					sum += input.constScanLine(tap + first)[column * kChannels + channel] * weight[tap];
				out[column * kChannels + channel] = clip8(sum);
			}
		}
	}
	return output;
}

// Convert.c, rgbA2rgba: MULDIV255 of each colour channel by alpha.
void premultiply(QImage &image)
{
	for (int row = 0; row < image.height(); ++row) {
		uchar *pixel = image.scanLine(row);
		for (int column = 0; column < image.width(); ++column, pixel += kChannels) {
			const unsigned alpha = pixel[3];
			for (int channel = 0; channel < 3; ++channel) {
				const unsigned product = pixel[channel] * alpha + 128;
				pixel[channel] = uchar(((product >> 8) + product) >> 8);
			}
		}
	}
}

// Convert.c, rgba2rgbA.
void unpremultiply(QImage &image)
{
	for (int row = 0; row < image.height(); ++row) {
		uchar *pixel = image.scanLine(row);
		for (int column = 0; column < image.width(); ++column, pixel += kChannels) {
			const int alpha = pixel[3];
			if (alpha == 255 || alpha == 0)
				continue;
			for (int channel = 0; channel < 3; ++channel)
				pixel[channel] = uchar(std::clamp((255 * pixel[channel]) / alpha, 0, 255));
		}
	}
}

// Python's float % 1.0: the remainder takes the divisor's sign.
double pythonModOne(double value)
{
	double remainder = std::fmod(value, 1.0);
	if (remainder != 0.0 && remainder < 0.0)
		remainder += 1.0;
	return remainder;
}

// colorsys.rgb_to_hsv
void rgbToHsv(double r, double g, double b, double &hue, double &saturation, double &value)
{
	const double maxc = std::max({r, g, b});
	const double minc = std::min({r, g, b});
	const double rangec = maxc - minc;
	value = maxc;
	if (minc == maxc) {
		hue = 0.0;
		saturation = 0.0;
		return;
	}
	saturation = rangec / maxc;
	const double rc = (maxc - r) / rangec;
	const double gc = (maxc - g) / rangec;
	const double bc = (maxc - b) / rangec;
	double h;
	if (r == maxc)
		h = bc - gc;
	else if (g == maxc)
		h = 2.0 + rc - bc;
	else
		h = 4.0 + gc - rc;
	hue = pythonModOne(h / 6.0);
}

int pythonRound(double value)
{
	return int(std::nearbyint(value));
}

int binDistance(int first, int second)
{
	const auto wrapped = [](int value) { return ((value % kHueBins) + kHueBins) % kHueBins; };
	return std::min(wrapped(first - second), wrapped(second - first));
}

} // namespace

QImage pillowResizeRgba(const QImage &image, int width, int height)
{
	if (image.width() == width && image.height() == height)
		return image.copy();  // Image.resize returns a copy before any conversion
	QImage premultiplied = image.convertToFormat(QImage::Format_RGBA8888);
	premultiply(premultiplied);
	const Coefficients vertical = coefficients(premultiplied.height(), height);
	const bool needHorizontal = width != premultiplied.width();
	const bool needVertical = height != premultiplied.height();
	const int firstRow = vertical.bounds[0];
	const int lastRow = vertical.bounds[height * 2 - 2] + vertical.bounds[height * 2 - 1];
	QImage current = premultiplied;
	QVector<int> verticalBounds = vertical.bounds;
	if (needHorizontal) {
		for (int row = 0; row < height; ++row)
			verticalBounds[row * 2] -= firstRow;
		current = horizontalPass(premultiplied, width, firstRow, lastRow - firstRow, coefficients(premultiplied.width(), width));
	}
	if (needVertical)
		current = verticalPass(current, height, verticalBounds, vertical);
	unpremultiply(current);
	return current;
}

QColor artworkTrayColor(const QByteArray &artwork)
{
	if (artwork.isEmpty())
		return {};
	QImage decoded = decodeArtwork(artwork);
	if (decoded.isNull())
		return {};
	decoded = decoded.convertToFormat(QImage::Format_RGBA8888);
	const int side = std::min(decoded.width(), decoded.height());
	const int left = (decoded.width() - side) / 2;
	const int top = (decoded.height() - side) / 2;
	const QImage sample = pillowResizeRgba(decoded.copy(left, top, side, side), kSampleSide, kSampleSide);

	struct Ink {
		double hue;
		int red, green, blue;
	};
	int total = 0, neutral = 0, vivid = 0;
	std::array<int, kHueBins> hues{};
	QVector<Ink> inks;
	for (int row = 0; row < sample.height(); ++row) {
		const uchar *pixel = sample.constScanLine(row);
		for (int column = 0; column < sample.width(); ++column, pixel += kChannels) {
			const int red = pixel[0], green = pixel[1], blue = pixel[2], alpha = pixel[3];
			if (alpha < kOpaqueAlpha)
				continue;
			total += 1;
			double hue, saturation, value;
			rgbToHsv(red / 255.0, green / 255.0, blue / 255.0, hue, saturation, value);
			if (std::max({red, green, blue}) - std::min({red, green, blue}) < kNeutralChannelSpread || saturation < kNeutralSaturation) {
				neutral += 1;
			} else if (saturation >= kVividSaturation && value >= kVividValue) {
				vivid += 1;
				hues[int(hue * kHueBins) % kHueBins] += 1;
				inks.append({hue, red, green, blue});
			}
		}
	}
	if (!total || double(neutral) / total < kLeastNeutralShare)
		return {};
	const double vividShare = double(vivid) / total;
	if (!(kLeastVividShare <= vividShare && vividShare <= kMostVividShare))
		return {};
	if (double(total - neutral - vivid) / total > kMostMutedShare)
		return {};
	auto around = [](const std::array<int, kHueBins> &bins, int index) {
		int sum = 0;
		for (int offset = -kNeighbourBins; offset <= kNeighbourBins; ++offset)
			sum += bins[((index + offset) % kHueBins + kHueBins) % kHueBins];
		return sum;
	};
	int peak = 0;
	for (int index = 1; index < kHueBins; ++index) {
		if (around(hues, index) > around(hues, peak))
			peak = index;  // max() keeps the first of equal values
	}
	const int primary = around(hues, peak);
	std::array<int, kHueBins> remaining{};
	for (int index = 0; index < kHueBins; ++index)
		remaining[index] = binDistance(index, peak) > kSeparateHueBins ? hues[index] : 0;
	int secondary = 0;
	for (int index = 0; index < kHueBins; ++index)
		secondary = std::max(secondary, around(remaining, index));
	if (double(primary) / vivid < kLeastPrimaryShare || double(primary + secondary) / vivid < kLeastTwoHueShare)
		return {};
	const double peakHue = double(peak) / kHueBins;
	long long weight = 0, red = 0, green = 0, blue = 0;
	for (const Ink &ink : inks) {
		if (std::min(pythonModOne(ink.hue - peakHue), pythonModOne(peakHue - ink.hue)) <= kInkHueReach) {
			weight += 1;
			red += ink.red;
			green += ink.green;
			blue += ink.blue;
		}
	}
	if (!weight)
		return {};
	QColor color(pythonRound(double(red) / weight), pythonRound(double(green) / weight), pythonRound(double(blue) / weight));
	color.setHslF(color.hslHueF(), color.hslSaturationF(), std::max(kLeastTrayLightness, std::min(kMostTrayLightness, double(color.lightnessF()))));
	return color;
}
