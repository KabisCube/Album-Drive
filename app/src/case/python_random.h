// Python's random.Random (CPython 3.14), the parts case_finish.finish_for_album uses, so every album keeps the
// scratches and light it had in the Python app. Checked against Python's own output by tools/check_case_finish.py.
#pragma once

#include <QByteArray>
#include <array>
#include <cstdint>
#include <optional>

// hashlib.blake2b(data, digest_size=8), RFC 7693. The digest size is part of BLAKE2b's parameter block, so this
// is not a shortened BLAKE2b-512.
std::array<uint8_t, 8> blake2b64(const QByteArray &data);

class PythonRandom
{
public:
	// random.Random(seed) for a non-negative integer that fits in 64 bits.
	explicit PythonRandom(uint64_t seed);

	double random();                          // random.random()
	uint32_t getrandbits(int bitCount);       // random.getrandbits(k) for 1 <= k <= 32
	int randbelow(int limit);                 // random._randbelow_with_getrandbits(n), n > 0
	int randrange(int stop);                  // random.randrange(stop)
	int randint(int low, int high);           // random.randint(a, b)
	double uniform(double low, double high);  // random.uniform(a, b)
	double gauss(double mean, double deviation); // random.gauss(mu, sigma), with its cached second value

private:
	static constexpr int kStateSize = 624;
	uint32_t nextWord();
	void initGenrand(uint32_t seed);
	void initByArray(const uint32_t *key, int keyLength);

	std::array<uint32_t, kStateSize> m_state{};
	int m_index = kStateSize + 1;
	std::optional<double> m_gaussNext;
};
