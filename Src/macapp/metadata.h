/*
  The names of the songs.

  The names of a song are in the tags of the file of it.  This window
  shows them and writes them back into the file, the same way the client
  of windows does it.
*/

#ifndef NULLSOFT_WINAMP_MAC_METADATA_H
#define NULLSOFT_WINAMP_MAC_METADATA_H

#include <objc/objc.h>

@class NSWindow;

class SkinWindow;

/*
  The window of the names of the songs opens, with the names of the songs
  that are chosen in the list of the songs.  The window is returned, so
  that a picture of it can be made.
*/
NSWindow *WinampShowMetadata(SkinWindow *window);

#endif
