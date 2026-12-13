#include "case_finish.h"

#include "python_random.h"

#include <QJsonObject>
#include <cmath>

namespace {

constexpr double kPi = 3.14159265358979323846;
// finish_for_album
constexpr int kVariants = 5;
constexpr double kCenterLow = 0.2, kCenterHigh = 0.8;
constexpr double kSpreadLow = 0.32, kSpreadHigh = 0.56;
constexpr int kStrengthLow = 65, kStrengthHigh = 90;
constexpr double kDirectionLow = 30, kDirectionHigh = 43;
constexpr double kHeavyWearShare = 0.28;  // random() below this gives the heavier wear
// worn_plastic
constexpr int kHeavyGroupsLow = 2, kHeavyGroupsHigh = 3;
constexpr double kFirstGroupAngleLow = -78, kFirstGroupAngleHigh = -48;
constexpr double kSecondGroupAngleLow = 48, kSecondGroupAngleHigh = 78;
constexpr double kGroupCenterXLow = 0.2, kGroupCenterXHigh = 0.8;
constexpr double kGroupCenterYLow = 0.25, kGroupCenterYHigh = 0.75;
constexpr int kLightScratchesLow = 4, kLightScratchesHigh = 6;
constexpr int kHeavyScratchesLow = 4, kHeavyScratchesHigh = 7;
constexpr double kAngleJitter = 0.23;
constexpr double kLightLengthLow = 0.06, kLightLengthHigh = 0.28;
constexpr double kHeavyLengthLow = 0.07, kHeavyLengthHigh = 0.4;
constexpr double kPlacementDeviation = 0.17;
constexpr double kPlacementLow = 0.02, kPlacementHigh = 0.98;
constexpr double kBendShare = 0.025;
constexpr int kPointSteps = 10;               // 11 points, 10 segments
constexpr int kLightOpacityLow = 55, kLightOpacityHigh = 95;
constexpr int kHeavyOpacityLow = 55, kHeavyOpacityHigh = 110;
constexpr double kShallowShare = 0.18;
constexpr double kShallowExposureLow = 0.18, kShallowExposureHigh = 0.45;
constexpr double kExposureLow = 0.6, kExposureHigh = 1.0;
constexpr double kAlphaShapeExponent = 0.6;
constexpr double kWidthLow = 0.15, kWidthHigh = 0.3;

// math.radians: x * degToRad, with degToRad = pi / 180 rounded once (CPython's mathmodule.c). Writing
// degrees * pi / 180 rounds differently and moved some scratches by the last bit.
constexpr double kDegreesToRadians = kPi / 180.0;
double radians(double degrees)
{
	return degrees * kDegreesToRadians;
}

// Python's round(): halves go to the even neighbour.
int pythonRound(double value)
{
	return int(std::nearbyint(value));
}

uint64_t seedFor(const QString &key)
{
	const std::array<uint8_t, 8> digest = blake2b64(key.toUtf8());
	uint64_t seed = 0;
	for (uint8_t byte : digest)
		seed = (seed << 8) | byte;  // int.from_bytes(..., 'big')
	return seed;
}

QJsonArray wornPlastic(PythonRandom &rng, bool light)
{
	QJsonArray scratches;
	const int groups = light ? 1 : rng.randint(kHeavyGroupsLow, kHeavyGroupsHigh);
	for (int group = 0; group < groups; ++group) {
		const double direction = radians(group % 2 == 0 ? rng.uniform(kFirstGroupAngleLow, kFirstGroupAngleHigh)
			: rng.uniform(kSecondGroupAngleLow, kSecondGroupAngleHigh));
		const double centerX = rng.uniform(kGroupCenterXLow, kGroupCenterXHigh);
		const double centerY = rng.uniform(kGroupCenterYLow, kGroupCenterYHigh);
		const int count = light ? rng.randint(kLightScratchesLow, kLightScratchesHigh)
			: rng.randint(kHeavyScratchesLow, kHeavyScratchesHigh);
		for (int scratchIndex = 0; scratchIndex < count; ++scratchIndex) {
			const double angle = direction + rng.uniform(-kAngleJitter, kAngleJitter);
			const double length = light ? rng.uniform(kLightLengthLow, kLightLengthHigh) : rng.uniform(kHeavyLengthLow, kHeavyLengthHigh);
			const double dx = std::cos(angle) * length;
			const double dy = std::sin(angle) * length;
			const double x = std::max(kPlacementLow, std::min(kPlacementHigh, centerX + rng.gauss(0, kPlacementDeviation))) - dx / 2;
			const double y = std::max(kPlacementLow, std::min(kPlacementHigh, centerY + rng.gauss(0, kPlacementDeviation))) - dy / 2;
			const double bend = length * rng.uniform(-kBendShare, kBendShare);
			QJsonArray points;
			for (int step = 0; step <= kPointSteps; ++step) {
				const double t = step / double(kPointSteps);
				points.append(QJsonArray{x + dx * t - std::sin(angle) * bend * std::sin(kPi * t),
					y + dy * t + std::cos(angle) * bend * std::sin(kPi * t)});
			}
			const int opacity = light ? rng.randint(kLightOpacityLow, kLightOpacityHigh) : rng.randint(kHeavyOpacityLow, kHeavyOpacityHigh);
			QJsonArray alphas;
			for (int step = 0; step < kPointSteps; ++step) {
				const double exposure = rng.random() < kShallowShare ? rng.uniform(kShallowExposureLow, kShallowExposureHigh)
					: rng.uniform(kExposureLow, kExposureHigh);
				alphas.append(pythonRound(opacity * std::pow(std::sin(kPi * (step + 0.5) / kPointSteps), kAlphaShapeExponent) * exposure));
			}
			const double width = rng.uniform(kWidthLow, kWidthHigh);
			scratches.append(QJsonObject{{QStringLiteral("points"), points}, {QStringLiteral("width"), width},
				{QStringLiteral("alphas"), alphas}});
		}
	}
	return scratches;
}

} // namespace

QJsonArray albumScratches(const QString &key)
{
	PythonRandom rng(seedFor(key));
	// The light of each case is shared now (case_finish.SHARED_LIGHT), but these draws still come first.
	rng.randrange(kVariants);
	rng.uniform(kCenterLow, kCenterHigh);
	rng.uniform(kSpreadLow, kSpreadHigh);
	rng.randint(kStrengthLow, kStrengthHigh);
	rng.uniform(kDirectionLow, kDirectionHigh);
	const bool light = rng.random() >= kHeavyWearShare;
	return wornPlastic(rng, light);
}
