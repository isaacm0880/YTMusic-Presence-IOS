#include "../tweak/DirectPresencePolicy.h"
#include <assert.h>
#include <stdio.h>
int main(void) {
    MMPPresenceTimes a=MMPPresenceTime(1800000000,30,180,1);
    assert(a.start_ms==1799999970000ULL && a.end_ms==1800000150000ULL);
    MMPPresenceTimes b=MMPPresenceTime(1800000005,35,180,1);
    assert(!MMPPresenceTimeChanged(a,b));
    assert(MMPPresenceTimeChanged(a,MMPPresenceTime(1800000005,60,180,1)));
    assert(!MMPPresenceTime(1800000000,30,180,0).start_ms);
    assert(!MMPPresenceTime(1800000000,180,180,1).start_ms);
    assert(!MMPPresenceTime(1800000000,NAN,180,1).start_ms);
    assert(!MMPPresenceTime(1800000000,1,0,1).start_ms);
    assert(!MMPPresenceTime(INFINITY,1,180,1).start_ms);
    assert(MMPPresenceTimeChanged(a,(MMPPresenceTimes){0,0}));
    assert(MMPPresenceTime(1800000000,30,180,2).start_ms==1799999985000ULL);
    assert(MMPPresenceCanSend(1,0,false));
    assert(!MMPPresenceCanSend(9,5,false));
    assert(MMPPresenceCanSend(10,5,false));
    assert(!MMPPresenceCanSend(19,5,true));
    assert(MMPPresenceCanSend(20,5,true));
    puts("Direct presence policy passed (15 assertions)");
}
