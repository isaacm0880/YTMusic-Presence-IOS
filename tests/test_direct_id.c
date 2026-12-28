#include "../tweak/DirectID.h"
#include <assert.h>
#include <stdio.h>
int main(void) {
    uint64_t v=0;
    assert(MMPParseAppID("1234567890123456789",&v)&&v==UINT64_C(1234567890123456789));
    assert(MMPParseAppID("18446744073709551615",&v)&&v==UINT64_MAX);
    assert(!MMPParseAppID("18446744073709551616",&v));
    const char *bad[]={NULL,"","0","01","-1","+1"," 1","1 ","1.0","123abc","123\n"};
    for (unsigned i=0;i<sizeof(bad)/sizeof(bad[0]);i++) assert(!MMPParseAppID(bad[i],NULL));
    puts("Direct application ID validation passed");
}
