#include "slider_math.h"

#include <climits>
#include <cstdint>

namespace sliders {
namespace {
// QStyle::sliderPositionFromValue takes the double path past this range.
constexpr std::uint32_t kExactRangeLimit = std::uint32_t(INT_MAX) / 4096;
}  // namespace

int positionFromValue(int minimum, int maximum, int value, int span, bool upsideDown)
{
	if (span <= 0 || maximum <= minimum)
		return 0;
	if (value < minimum)
		return upsideDown ? span : 0;
	if (value > maximum)
		return upsideDown ? 0 : span;
	const std::uint32_t range = std::uint32_t(std::int64_t(maximum) - minimum);
	const std::uint32_t place = upsideDown ? std::uint32_t(std::int64_t(maximum) - value)
										   : std::uint32_t(std::int64_t(value) - minimum);
	const std::uint32_t unsignedSpan = std::uint32_t(span);
	if (range > kExactRangeLimit)
		return int(double(place) / (double(range) / span));
	if (range > unsignedSpan)
		return int((2 * place * unsignedSpan + range) / (2 * range));
	const std::uint32_t whole = unsignedSpan / range;
	const std::uint32_t rest = unsignedSpan % range;
	return int(place * whole + (2 * place * rest + range) / (2 * range));
}

int valueFromPosition(int minimum, int maximum, int position, int span, bool upsideDown)
{
	if (span <= 0 || position <= 0)
		return upsideDown ? maximum : minimum;
	if (position >= span)
		return upsideDown ? minimum : maximum;
	const std::int64_t range = std::int64_t(maximum) - minimum;
	int amount = 0;
	if (std::int64_t(span) > range) {
		amount = int((2 * range * position + span) / (std::int64_t(2) * span));
	} else {
		const std::int64_t whole = range / span;
		const std::int64_t rest = range % span;
		amount = int(position * whole + (2 * rest * position + span) / (std::int64_t(2) * span));
	}
	return upsideDown ? maximum - amount : amount + minimum;
}

}  // namespace sliders
