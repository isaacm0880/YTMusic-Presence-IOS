#pragma once
#include <stdbool.h>
#include <stdint.h>
// Decimal Discord snowflake: nonzero, canonical, no overflow or whitespace.
static inline bool MMPParseAppID(const char *s, uint64_t *out) {
    if (!s || !*s || *s == '0') return false;
    uint64_t v=0;
    for (; *s; ++s) {
        if (*s<'0'||*s>'9') return false;
        unsigned d=(unsigned)(*s-'0');
        if (v>(UINT64_MAX-d)/10) return false;
        v=v*10+d;
    }
    if (out) *out=v;
    return true;
}
