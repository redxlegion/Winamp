#ifndef __REGION_H
#define NULLSOFT_WASABI_API_WND_OSX_REGION_H

/*
  The macOS region implementation lives in the tataki library, which the
  Wasabi api layer depends on anyway.  Keeping a single implementation is
  important: the api layer and the plugins are linked into the same binary,
  and two copies of the RegionI class would mean two sets of symbols with
  the same names.
*/
#include <tataki/region/mac/region.h>

#endif
