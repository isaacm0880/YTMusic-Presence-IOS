#include "../tweak/DirectArtwork.h"
#include <assert.h>
#include <string.h>
int main(void) {
    assert(!strcmp(MMPThumbnailName(true,false),"mqdefault"));
    assert(!strcmp(MMPThumbnailName(false,false),"maxresdefault"));
    assert(!strcmp(MMPThumbnailName(true,true),"hqdefault"));
    assert(!strcmp(MMPThumbnailName(false,true),"hqdefault"));
    assert(MMPThumbnailUsable(320,180));
    assert(MMPThumbnailUsable(480,360));
    assert(!MMPThumbnailUsable(120,90));
    return 0;
}
