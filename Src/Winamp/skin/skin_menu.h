/*
  The menu of the player, the one that opens under the button of the menu
  of the title bar.

  It is made here, apart from the window of the player, so that it can be
  looked at without a window.
*/

#ifndef _SKIN_MENU_H
#define _SKIN_MENU_H

#import <AppKit/AppKit.h>

class SkinWindow;
class SkinPlaylistWindow;
class SkinEqualizerWindow;

/*
  The place in the view of the window where a menu opens.  The skin is
  drawn with its origin at the top left of the window, while the view of
  the window has its origin at the bottom left, so the place of the menu
  is turned over.  The x and the y are the place in the skin, and the
  scale is the number of the points of the skin in a point of the view
  (the window is twice the size when the skin is drawn twice the size).
*/
NSPoint SkinMenuPlace(NSView *view, int x, int y, int scale);

/*
  The menu of the player.  The actions of it are done by the object that
  has the window of the player, which the chain of the responders finds.
*/
NSMenu *SkinCreatePlayerMenu(SkinWindow *window);

/*
  The menu of the bar of the system.  It holds the files of the player,
  the songs of it, the windows of it and the options of it, the same way
  the menu of the client of windows holds them.
*/
NSMenu *SkinCreateAppMenu(SkinWindow *window);

/*
  The menus that were made for the bar of the system are put into the
  bar, in the order they were made in.
*/
void SkinInstallAppMenu(NSMenu *bar, NSMenu *menus);

/*
  The menu of the presets of the equalizer, the one that opens under the
  button of the presets of the window of the equalizer.
*/
NSMenu *SkinCreateEqualizerPresetsMenu(SkinEqualizerWindow *window);

/*
  The menu of the list of the songs, the one that opens with the right
  button of the mouse.
*/
NSMenu *SkinCreatePlaylistMenu(SkinPlaylistWindow *window);

/*
  The menus that the right button of the mouse opens on the window of
  the player.  The original opens a menu of its own for every part of
  the window: the one of the time, the one of the sound, the one of the
  buttons and the one of the player itself.
*/
NSMenu *SkinCreateTimeMenu(SkinWindow *window);
NSMenu *SkinCreateOptionsMenu(SkinWindow *window);
NSMenu *SkinCreateVisualisationMenu(SkinWindow *window);
NSMenu *SkinCreateSongTitleMenu(SkinWindow *window);
NSMenu *SkinCreateButtonMenu(SkinWindow *window, int button);
NSMenu *SkinCreateEjectMenu();
NSMenu *SkinCreateShuffleMenu(SkinWindow *window);
NSMenu *SkinCreateSeekMenu(SkinWindow *window);
NSMenu *SkinCreateRepeatMenu(SkinWindow *window);
NSMenu *SkinCreateEqualizerButtonMenu(SkinWindow *window);
NSMenu *SkinCreatePlaylistButtonMenu(SkinWindow *window);

/*
  The menus of the buttons at the bottom of the window of the list, the
  same way the client of windows opens them.
*/
NSMenu *SkinCreatePlaylistAddMenu();
NSMenu *SkinCreatePlaylistRemoveMenu();
NSMenu *SkinCreatePlaylistRemoveFilesMenu();
NSMenu *SkinCreatePlaylistSelectMenu();
NSMenu *SkinCreatePlaylistMiscMenu();
NSMenu *SkinCreatePlaylistFileInfoMenu();
NSMenu *SkinCreatePlaylistSortMenu();
NSMenu *SkinCreatePlaylistMiscOptionsMenu();
NSMenu *SkinCreatePlaylistListMenu();

#endif
