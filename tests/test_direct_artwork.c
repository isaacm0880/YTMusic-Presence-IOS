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
    assert(MMPArtworkUsable(320,320,true));
    assert(MMPArtworkUsable(640,640,true));
    assert(!MMPArtworkUsable(480,360,true));
    assert(!MMPArtworkUsable(320,180,true));
    assert(!MMPArtworkUsable(120,120,true));
    assert(MMPArtworkUsable(320,180,false));
    return 0;
}
