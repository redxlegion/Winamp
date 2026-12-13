/*
  The window of the artwork.

  The picture of the album of the song is shown in this window, and it
  can be written into the file of the song, taken out of it, copied and
  saved as a file, the same way the client of windows does it in the page
  of the artwork of the window of the information of the song.
*/

#ifndef NULLSOFT_WINAMP_SKIN_ARTWORK_H
#define NULLSOFT_WINAMP_SKIN_ARTWORK_H

/*
  The headers of the runtime of the objective C come here and not the
  ones of the foundation, for the macros of the foundation get in the way
  of the ones of the api layer of the player.
*/
#include <objc/objc.h>

@class NSWindow;

/*
  The window of the artwork opens, with the picture of the album of the
  song of the file that is named.
*/
NSWindow *WinampShowArtwork(const wchar_t *file);

#endif
