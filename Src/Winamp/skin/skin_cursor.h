/*
  The cursors of the pointer of the mouse.

  The client of windows has twenty nine of them: one for every place of
  the windows of the skin where the shape of the pointer is not the
  ordinary one.  The order of them is the one of the table of the cursors
  of the client of windows, so that the player and the client of windows
  have the same cursors in the same places.
*/

#ifndef NULLSOFT_WINAMP_SKIN_CURSOR_H
#define NULLSOFT_WINAMP_SKIN_CURSOR_H

#include <bfc/wasabi_std_wnd.h>
#include <CoreGraphics/CoreGraphics.h>

enum
{
  /* the main window, the way it is */
  SKIN_CURSOR_VOLUME = 0,    /* the volume and the balance of the sound */
  SKIN_CURSOR_POSITION,      /* the place of the song */
  SKIN_CURSOR_SHADE,         /* the button that rolls the window up */
  SKIN_CURSOR_MINIMIZE,      /* the button that makes the window small */
  SKIN_CURSOR_CLOSE,         /* the button that closes the window */
  SKIN_CURSOR_MENU,          /* the menu of the window */
  SKIN_CURSOR_TITLE,         /* the title of the window */
  SKIN_CURSOR_SONGNAME,      /* the name of the song */
  SKIN_CURSOR_DEFAULT,       /* the rest of the window */

  /* the main window, rolled up into a bar */
  SKIN_CURSOR_SHADE_SHADE,
  SKIN_CURSOR_SHADE_MINIMIZE,
  SKIN_CURSOR_SHADE_POSITION,
  SKIN_CURSOR_SHADE_CLOSE,
  SKIN_CURSOR_SHADE_MENU,
  SKIN_CURSOR_SHADE_DEFAULT,

  /* the window of the list of the songs */
  SKIN_CURSOR_PLAYLIST_SHADE,
  SKIN_CURSOR_PLAYLIST_CLOSE,
  SKIN_CURSOR_PLAYLIST_TITLE,
  SKIN_CURSOR_PLAYLIST_SCROLL,
  SKIN_CURSOR_PLAYLIST_SIZE,
  SKIN_CURSOR_PLAYLIST_DEFAULT,

  /* the window of the list of the songs, rolled up into a bar */
  SKIN_CURSOR_PLAYLIST_SHADE_SHADE,
  SKIN_CURSOR_PLAYLIST_SHADE_CLOSE,
  SKIN_CURSOR_PLAYLIST_SHADE_SIZE,
  SKIN_CURSOR_PLAYLIST_SHADE_DEFAULT,

  /* the window of the sound */
  SKIN_CURSOR_EQUALIZER_SLIDER,
  SKIN_CURSOR_EQUALIZER_CLOSE,
  SKIN_CURSOR_EQUALIZER_TITLE,
  SKIN_CURSOR_EQUALIZER_DEFAULT,

  SKIN_CURSOR_COUNT
};

/*
  The cursors are read out of the skin of the user and out of the skin
  that is built into the player: the ones of the user are the ones that
  are wanted, and the ones of the player are the ones that are used when
  the skin of the user does not have them.
*/
void SkinCursorsLoad(const wchar_t *skinDirectory, const wchar_t *builtinDirectory);

/* the cursors are let go of */
void SkinCursorsUnload();

/*
  The picture of a cursor of the player, with the place of the point of
  it.  There is no picture when the player has no cursor of that place.
*/
bool SkinCursorGet(int slot, CGImageRef *image, int *hotX, int *hotY);

/*
  The shape of the pointer of the mouse is put on the window, the same
  way the client of windows puts it there when it asks for it.
*/
void SkinCursorSet(HWND hWnd, int slot);

#endif
