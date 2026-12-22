#pragma once
#include <math.h>
#include <stdbool.h>
#include <stdint.h>
typedef struct { uint64_t start_ms,end_ms; } MMPPresenceTimes;
// Activity SDK 1.11 accepts milliseconds. Convert elapsed media time to
// elapsed wall time so rates other than 1.0 remain usable.
static inline MMPPresenceTimes MMPPresenceTime(double unix_seconds,double position,double duration,double rate) {
    MMPPresenceTimes empty={0,0};
    if (!isfinite(unix_seconds)||unix_seconds<1000000000||unix_seconds>10000000000.0||
        !isfinite(position)||position<0||!isfinite(duration)||duration<=0||duration>86400||
        position>=duration||!isfinite(rate)||rate<0.25||rate>4) return empty;
    MMPPresenceTimes t={(uint64_t)llround((unix_seconds-position/rate)*1000),
                         (uint64_t)llround((unix_seconds+(duration-position)/rate)*1000)};
    return t;
}
static inline bool MMPPresenceTimeChanged(MMPPresenceTimes a,MMPPresenceTimes b) {
    if ((a.start_ms==0)!=(b.start_ms==0)) return true;
    uint64_t ds=a.start_ms>b.start_ms?a.start_ms-b.start_ms:b.start_ms-a.start_ms;
    uint64_t de=a.end_ms>b.end_ms?a.end_ms-b.end_ms:b.end_ms-a.end_ms;
    return ds>3000||de>3000;
}
static inline bool MMPPresenceCanSend(double now,double last,bool failed) {
    return isfinite(now)&&isfinite(last)&&(last<=0||now<last||now-last>=(failed?15.0:5.0));
}
