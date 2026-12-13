/*
  The window that says what this player is.

  It has the pages of the window of the client of windows: the
  information of the player, the people that made it, the keys of the
  keyboard of it and the versions of it.
*/

#ifndef WINAMP_MAC_ABOUT_H
#define WINAMP_MAC_ABOUT_H

#include <objc/objc.h>

class SkinWindow;
class Config;

@class NSWindow;

/*
  The window that says what this player is.  It is made once and shown
  again when it is asked for.  The window that is made is given back, so
  that it can be pictured.
*/
NSWindow *WinampShowAbout(SkinWindow *window, Config *config);

#endif
