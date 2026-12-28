#pragma once
#include <stdbool.h>
static inline const char *MMPThumbnailName(bool smaller, bool fallback) {
    if (fallback) return "hqdefault";
    return smaller ? "mqdefault" : "maxresdefault";
}
static inline bool MMPThumbnailUsable(double width, double height) {
    return width >= 240 && height >= 180;
}

static inline bool MMPArtworkUsable(double width, double height, bool square) {
    return MMPThumbnailUsable(width,height) && (!square || width==height);
}
