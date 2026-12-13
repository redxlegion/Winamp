/*
  The window that asks for a place on the network.

  It has the places that were used before in it, the same way the client
  of windows has them in it.
*/

#ifndef WINAMP_MAC_OPENLOCATION_H
#define WINAMP_MAC_OPENLOCATION_H

#include <objc/objc.h>

#include <string>

class Config;

@class NSWindow;

/*
  The place on the network is asked for.  The place that is asked for is
  put in the place that is given, and the window is closed when it is
  done.  The place that is given is empty when the window is closed
  without a place.
*/
void WinampAskForLocation(Config *config, std::wstring *place);

/*
  The window that asks for the place is made, without the place being
  asked for.  It is given back, so that it can be pictured.
*/
NSWindow *WinampCreateLocationWindow(Config *config, std::wstring *place);

#endif
