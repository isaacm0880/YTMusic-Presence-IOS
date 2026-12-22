#include "../tweak/PlaybackClock.h"
#include <assert.h>
#include <stdio.h>
static void eq(double a,double b){ assert(fabs(a-b)<0.00001); }
int main(void) {
 MMPClock c={0};
 eq(MMPClockUpdate(&c,true,140.73,1,100,296.18),140.73);
 eq(MMPClockUpdate(&c,false,140.73,1,110,296.18),150.73);
 eq(MMPClockUpdate(&c,false,34.25,1,111,296.18),34.25);
 eq(MMPClockUpdate(&c,false,34.25,1,116,296.18),39.25);
 eq(MMPClockUpdate(&c,false,47.95,0,120,296.18),47.95);
 eq(MMPClockUpdate(&c,false,47.95,0,130,296.18),47.95);
 eq(MMPClockUpdate(&c,false,47.95,1,131,296.18),47.95);
 eq(MMPClockUpdate(&c,false,47.95,1,141,296.18),57.95);
 eq(MMPClockUpdate(&c,false,47.95,0,143,296.18),59.95);
 eq(MMPClockUpdate(&c,false,47.95,0,150,296.18),59.95);
 eq(MMPClockUpdate(&c,false,47.95,2,151,296.18),59.95);
 eq(MMPClockUpdate(&c,false,47.95,2,156,296.18),69.95);
 eq(MMPClockUpdate(&c,true,0,1,157,222.34),0);
 eq(MMPClockUpdate(&c,false,0,1,500,222.34),222.34);
 eq(MMPClockUpdate(&c,false,0,1,501,222.34),222.34);
 assert(isnan(MMPClockUpdate(&c,false,NAN,1,502,222.34)));
 eq(MMPClockUpdate(&c,false,17,1,503,222.34),17);
 puts("Playback clock: all 17 assertions passed");
}
