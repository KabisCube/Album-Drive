#include "python_random.h"

#include <cmath>

namespace {

// RFC 7693, section 2.6 and 3.2.
constexpr std::array<uint64_t, 8> kBlakeInit = {
	0x6a09e667f3bcc908ULL, 0xbb67ae8584caa73bULL, 0x3c6ef372fe94f82bULL, 0xa54ff53a5f1d36f1ULL,
	0x510e527fade682d1ULL, 0x9b05688c2b3e6c1fULL, 0x1f83d9abfb41bd6bULL, 0x5be0cd19137e2179ULL};
constexpr uint8_t kBlakeSigma[12][16] = {
	{0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15}, {14, 10, 4, 8, 9, 15, 13, 6, 1, 12, 0, 2, 11, 7, 5, 3},
	{11, 8, 12, 0, 5, 2, 15, 13, 10, 14, 3, 6, 7, 1, 9, 4}, {7, 9, 3, 1, 13, 12, 11, 14, 2, 6, 5, 10, 4, 0, 15, 8},
	{9, 0, 5, 7, 2, 4, 10, 15, 14, 1, 11, 12, 6, 8, 3, 13}, {2, 12, 6, 10, 0, 11, 8, 3, 4, 13, 7, 5, 15, 14, 1, 9},
	{12, 5, 1, 15, 14, 13, 4, 10, 0, 7, 6, 3, 9, 2, 8, 11}, {13, 11, 7, 14, 12, 1, 3, 9, 5, 0, 15, 4, 8, 6, 2, 10},
	{6, 15, 14, 9, 11, 3, 0, 8, 12, 2, 13, 7, 1, 4, 10, 5}, {10, 2, 8, 4, 7, 6, 1, 5, 15, 11, 9, 14, 3, 12, 13, 0},
	{0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15}, {14, 10, 4, 8, 9, 15, 13, 6, 1, 12, 0, 2, 11, 7, 5, 3}};
constexpr int kBlakeBlockBytes = 128;
constexpr int kBlakeRounds = 12;
constexpr int kBlakeDigestBytes = 8;
// Parameter block word 0: digest length, no key, fanout 1, depth 1.
constexpr uint64_t kBlakeParameterFanoutDepth = 0x01010000ULL;

uint64_t rotateRight(uint64_t value, int bits)
{
	return (value >> bits) | (value << (64 - bits));
}

void blakeCompress(std::array<uint64_t, 8> &hash, const uint8_t *block, uint64_t byteCount, bool last)
{
	uint64_t message[16];
	for (int word = 0; word < 16; ++word) {
		uint64_t value = 0;
		for (int byte = 7; byte >= 0; --byte)
			value = (value << 8) | block[word * 8 + byte];
		message[word] = value;
	}
	uint64_t v[16];
	for (int index = 0; index < 8; ++index) {
		v[index] = hash[index];
		v[index + 8] = kBlakeInit[index];
	}
	v[12] ^= byteCount;  // the counter's high word stays 0: no album key is anywhere near 2^64 bytes
	if (last)
		v[14] = ~v[14];
	auto mix = [&v](int a, int b, int c, int d, uint64_t x, uint64_t y) {
		v[a] = v[a] + v[b] + x;
		v[d] = rotateRight(v[d] ^ v[a], 32);
		v[c] = v[c] + v[d];
		v[b] = rotateRight(v[b] ^ v[c], 24);
		v[a] = v[a] + v[b] + y;
		v[d] = rotateRight(v[d] ^ v[a], 16);
		v[c] = v[c] + v[d];
		v[b] = rotateRight(v[b] ^ v[c], 63);
	};
	for (int round = 0; round < kBlakeRounds; ++round) {
		const uint8_t *s = kBlakeSigma[round];
		mix(0, 4, 8, 12, message[s[0]], message[s[1]]);
		mix(1, 5, 9, 13, message[s[2]], message[s[3]]);
		mix(2, 6, 10, 14, message[s[4]], message[s[5]]);
		mix(3, 7, 11, 15, message[s[6]], message[s[7]]);
		mix(0, 5, 10, 15, message[s[8]], message[s[9]]);
		mix(1, 6, 11, 12, message[s[10]], message[s[11]]);
		mix(2, 7, 8, 13, message[s[12]], message[s[13]]);
		mix(3, 4, 9, 14, message[s[14]], message[s[15]]);
	}
	for (int index = 0; index < 8; ++index)
		hash[index] ^= v[index] ^ v[index + 8];
}

// CPython's _randommodule.c and random.py.
constexpr int kMtShift = 397;
constexpr uint32_t kMatrixA = 0x9908b0dfU;
constexpr uint32_t kUpperMask = 0x80000000U;
constexpr uint32_t kLowerMask = 0x7fffffffU;
constexpr uint32_t kArraySeed = 19650218U;
constexpr double kTwoPi = 2.0 * 3.14159265358979323846;
constexpr double kRandomScale = 9007199254740992.0;  // 2^53
constexpr double kHighWordScale = 67108864.0;         // 2^26
constexpr int kHighWordShift = 5;
constexpr int kLowWordShift = 6;

} // namespace

std::array<uint8_t, 8> blake2b64(const QByteArray &data)
{
	std::array<uint64_t, 8> hash = kBlakeInit;
	hash[0] ^= kBlakeParameterFanoutDepth | kBlakeDigestBytes;
	const auto *bytes = reinterpret_cast<const uint8_t *>(data.constData());
	const qsizetype length = data.size();
	qsizetype offset = 0;
	// Every block but the last is compressed as it is; the last (possibly empty or partial) one is padded with zeros.
	while (length - offset > kBlakeBlockBytes) {
		blakeCompress(hash, bytes + offset, uint64_t(offset + kBlakeBlockBytes), false);
		offset += kBlakeBlockBytes;
	}
	uint8_t last[kBlakeBlockBytes] = {};
	for (qsizetype index = offset; index < length; ++index)
		last[index - offset] = bytes[index];
	blakeCompress(hash, last, uint64_t(length), true);
	std::array<uint8_t, 8> digest{};
	for (int byte = 0; byte < kBlakeDigestBytes; ++byte)
		digest[byte] = uint8_t(hash[byte / 8] >> (8 * (byte % 8)));
	return digest;
}

PythonRandom::PythonRandom(uint64_t seed)
{
	// random_seed: the absolute value as little-endian 32-bit words, at least one.
	uint32_t key[2] = {uint32_t(seed), uint32_t(seed >> 32)};
	initByArray(key, key[1] ? 2 : 1);
}

void PythonRandom::initGenrand(uint32_t seed)
{
	m_state[0] = seed;
	for (int index = 1; index < kStateSize; ++index)
		m_state[index] = 1812433253U * (m_state[index - 1] ^ (m_state[index - 1] >> 30)) + uint32_t(index);
	m_index = kStateSize;
}

void PythonRandom::initByArray(const uint32_t *key, int keyLength)
{
	initGenrand(kArraySeed);
	int i = 1;
	int j = 0;
	for (int count = std::max(kStateSize, keyLength); count > 0; --count) {
		m_state[i] = (m_state[i] ^ ((m_state[i - 1] ^ (m_state[i - 1] >> 30)) * 1664525U)) + key[j] + uint32_t(j);
		++i;
		++j;
		if (i >= kStateSize) {
			m_state[0] = m_state[kStateSize - 1];
			i = 1;
		}
		if (j >= keyLength)
			j = 0;
	}
	for (int count = kStateSize - 1; count > 0; --count) {
		m_state[i] = (m_state[i] ^ ((m_state[i - 1] ^ (m_state[i - 1] >> 30)) * 1566083941U)) - uint32_t(i);
		++i;
		if (i >= kStateSize) {
			m_state[0] = m_state[kStateSize - 1];
			i = 1;
		}
	}
	m_state[0] = 0x80000000U;  // MSB is 1, assuring a non-zero initial array
	m_index = kStateSize;
}

uint32_t PythonRandom::nextWord()
{
	if (m_index >= kStateSize) {
		auto twist = [this](int index, int next, int shifted) {
			const uint32_t y = (m_state[index] & kUpperMask) | (m_state[next] & kLowerMask);
			m_state[index] = m_state[shifted] ^ (y >> 1) ^ ((y & 1U) ? kMatrixA : 0U);
		};
		int index = 0;
		for (; index < kStateSize - kMtShift; ++index)
			twist(index, index + 1, index + kMtShift);
		for (; index < kStateSize - 1; ++index)
			twist(index, index + 1, index + kMtShift - kStateSize);
		twist(kStateSize - 1, 0, kMtShift - 1);
		m_index = 0;
	}
	uint32_t y = m_state[m_index++];
	y ^= (y >> 11);
	y ^= (y << 7) & 0x9d2c5680U;
	y ^= (y << 15) & 0xefc60000U;
	y ^= (y >> 18);
	return y;
}

double PythonRandom::random()
{
	const uint32_t high = nextWord() >> kHighWordShift;
	const uint32_t low = nextWord() >> kLowWordShift;
	return (high * kHighWordScale + low) / kRandomScale;
}

uint32_t PythonRandom::getrandbits(int bitCount)
{
	return nextWord() >> (32 - bitCount);
}

int PythonRandom::randbelow(int limit)
{
	int bitCount = 0;
	for (unsigned value = unsigned(limit); value; value >>= 1)
		++bitCount;
	uint32_t result = getrandbits(bitCount);
	while (result >= uint32_t(limit))
		result = getrandbits(bitCount);
	return int(result);
}

int PythonRandom::randrange(int stop)
{
	return randbelow(stop);
}

int PythonRandom::randint(int low, int high)
{
	return low + randbelow(high - low + 1);
}

double PythonRandom::uniform(double low, double high)
{
	return low + (high - low) * random();
}

double PythonRandom::gauss(double mean, double deviation)
{
	double z;
	if (m_gaussNext) {
		z = *m_gaussNext;
		m_gaussNext.reset();
	} else {
		const double angle = random() * kTwoPi;
		const double radius = std::sqrt(-2.0 * std::log(1.0 - random()));
		z = std::cos(angle) * radius;
		m_gaussNext = std::sin(angle) * radius;
	}
	return mean + z * deviation;
}
