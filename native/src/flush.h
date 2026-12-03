// SPDX-License-Identifier: Apache-2.0
// While one of these lives, numbers too small for a normal double count as zero on this thread (the
// CPU's flush-to-zero modes; the old setting comes back after). A filter or delay fading into silence
// otherwise works on denormals, many times slower: a `body` effect cost 43% of a core in silence
// against 0.7% with sound. Inaudible (under 1e-307), and within the engines' agreement with GDScript.
#pragma once

#include <cstdint>

#if defined(__SSE2__) || defined(_M_X64) || (defined(_M_IX86_FP) && _M_IX86_FP >= 2)
#include <immintrin.h>
#define AK_FLUSH_SSE
#elif defined(__aarch64__) && (defined(__GNUC__) || defined(__clang__))
#define AK_FLUSH_ARM64
#endif

namespace ak {

struct FlushDenormals {
#if defined(AK_FLUSH_SSE)
	unsigned int old;
	FlushDenormals() :
			old(_mm_getcsr()) { _mm_setcsr(old | 0x8040u); }   // FTZ and DAZ
	~FlushDenormals() { _mm_setcsr(old); }
#elif defined(AK_FLUSH_ARM64)
	uint64_t old;
	FlushDenormals() {
		asm volatile("mrs %0, fpcr" : "=r"(old));
		const uint64_t on = old | (1ull << 24);   // FZ
		asm volatile("msr fpcr, %0" : : "r"(on));
	}
	~FlushDenormals() { asm volatile("msr fpcr, %0" : : "r"(old)); }
#else
	FlushDenormals() {}
	~FlushDenormals() {}
#endif
	FlushDenormals(const FlushDenormals &) = delete;
	FlushDenormals &operator=(const FlushDenormals &) = delete;
};

} // namespace ak
