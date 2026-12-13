#ifndef NULLSOFT_WASABI_CANVAS_H
#define NULLSOFT_WASABI_API_WND_OSX_CANVAS_H

/*
  The macOS canvas implementation lives in the tataki library, which the
  Wasabi api layer depends on anyway.  Keeping a single implementation is
  important: the api layer and the plugins are linked into the same binary,
  and two copies of the Canvas class would mean two sets of symbols with
  the same names.
*/
#include <tataki/canvas/mac/canvas.h>

#endif
