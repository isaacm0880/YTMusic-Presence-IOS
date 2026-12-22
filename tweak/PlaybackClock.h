#ifndef MMP_PLAYBACK_CLOCK_H
#define MMP_PLAYBACK_CLOCK_H
#include <stdbool.h>
#include <math.h>
typedef struct { bool valid; double raw, rate, anchor, anchor_time; } MMPClock;
static inline void MMPClockReset(MMPClock *c) { *c=(MMPClock){0}; }
static inline double MMPClockProjected(const MMPClock *c, double now, double duration) {
    double p=c->anchor+fmax(0,now-c->anchor_time)*c->rate;
    return isfinite(duration)&&duration>0?fmin(fmax(0,p),duration):fmin(fmax(0,p),86400);
}
static inline double MMPClockUpdate(MMPClock *c,bool new_track,double raw,double rate,double now,double duration) {
    if (!isfinite(raw)||raw<0||!isfinite(rate)||rate<0||!isfinite(now)) { MMPClockReset(c); return NAN; }
    if (!c->valid||new_track||now<c->anchor_time||fabs(c->raw-raw)>0.005) {
        *c=(MMPClock){true,raw,rate,raw,now};
    } else if (fabs(c->rate-rate)>0.00001) {
        // If rate updates without a fresh elapsed value, retain the projected position.
        double p=MMPClockProjected(c,now,duration);
        *c=(MMPClock){true,raw,rate,p,now};
    }
    return MMPClockProjected(c,now,duration);
}
#endif
