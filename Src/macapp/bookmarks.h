/*
  The bookmarks of the player.

  The bookmarks are the songs that are kept for later.  The window of
  them has the bookmarks in it, and they can be taken out of it, the same
  way the client of windows does it.
*/

#ifndef NULLSOFT_WINAMP_MAC_BOOKMARKS_H
#define NULLSOFT_WINAMP_MAC_BOOKMARKS_H

#include <objc/objc.h>

class SkinWindow;
class Bookmarks;
@class NSWindow;

/*
  The window of the bookmarks opens, the same way the client of windows
  opens it: the bookmarks are in it, and they can be taken out of it.
  The window that is made is given back, so that it can be pictured.
*/
NSWindow *WinampShowBookmarks(SkinWindow *window, Bookmarks *bookmarks);

#endif
