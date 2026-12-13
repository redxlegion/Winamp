/*
  The commands that jump to a time of a song and to a song of the list.

  These are the windows of the client of windows: the window of the time
  has the length of the song and the place the song is at in it, and the
  window of the list of the songs has the songs of the list in it.
*/

#ifndef NULLSOFT_WINAMP_MAC_JUMP_H
#define NULLSOFT_WINAMP_MAC_JUMP_H

#include <objc/objc.h>

class SkinWindow;

/*
  The window of the time opens, the same way the client of windows opens
  it: the length of the song and the place it is at are in it.
*/
void WinampShowJumpToTime(SkinWindow *window);

/*
  The window of the list of the songs opens, the same way the client of
  windows opens it: the songs of the list are in it, and the song that is
  chosen plays.
*/
void WinampShowJumpToFile(SkinWindow *window);

#endif
