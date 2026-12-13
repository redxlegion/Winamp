/*
  The menu of the player, the one that opens under the button of the menu
  of the title bar.
*/

#include <bfc/wasabi_std_wnd.h>

/*
  AppKit drags in the Carbon scheduler header, which typedefs ThreadID.
  The api layer has a class of the same name, so the Carbon one is
  renamed while the AppKit headers are read.
*/
#define ThreadID CarbonThreadID
#import <AppKit/AppKit.h>
#undef ThreadID

/*
  Foundation defines MIN/MAX/ABS as macros; the bfc headers define
  function templates with the same names.  The bfc headers have been
  parsed already, so the macros can be dropped safely.
*/
#undef MIN
#undef MAX
#undef ABS

#include "skin.h"
#include "skin_menu.h"
#include "skin_window.h"
#include "../text.h"
#include "skin_playlist_window.h"
#include "skin_equalizer_window.h"
#include "../playback/bookmarks.h"
#include "../config/config.h"

/*
  The names of the port are wide, but the text of the system is in the
  bytes of the file.
*/
static NSString * _Nonnull nsStringFromWide(const std::wstring &text)
{
  NSString *result = [NSString stringWithUTF8String:Utf8FromWide(text).c_str()];
  /* the text of a menu is never nothing */
  return result ? result : @"";
}

/* the text of a name that is not valid utf-8 is empty */
static NSString * _Nonnull nsStringFromNarrow(const std::string &text)
{
  NSString *result = [NSString stringWithUTF8String:text.c_str()];
  return result ? result : @"";
}

/*
  The place in the view of the window where a menu opens.  The skin is
  drawn with its origin at the top left of the window, while the view of
  the window has its origin at the bottom left, so the place of the menu
  is turned over.
*/
NSPoint SkinMenuPlace(NSView *view, int x, int y, int scale)
{
  CGFloat height = NSHeight(view.bounds);

  return NSMakePoint((CGFloat)x * scale, height - (CGFloat)y * scale);
}

/*
  The menu of the player, the one that opens under the button of the menu
  of the title bar.

  The menu has the shape the one of the client of windows has: the files
  that are played, the options of the player and the songs of the list
  are in menus of their own.
*/
NSMenu *SkinCreatePlayerMenu(SkinWindow *window)
{
  NSMenu *menu = [[NSMenu alloc] init];

  /*
    The actions of the menu are done by the object that has the window of
    the player, which the chain of the responders finds.
  */
  [menu addItemWithTitle:@"About Winamp…" action:@selector(aboutWinamp:) keyEquivalent:@""];
  [menu addItem:[NSMenuItem separatorItem]];

  /* the files that are played */
  {
    NSMenuItem *item = [menu addItemWithTitle:@"Play" action:nil keyEquivalent:@""];

    NSMenu *sub = [[NSMenu alloc] init];
    [sub addItemWithTitle:@"File…" action:@selector(openFile:) keyEquivalent:@""];
    [sub addItemWithTitle:@"URL…" action:@selector(openUrl:) keyEquivalent:@""];
    [sub addItemWithTitle:@"Folder…" action:@selector(addFolderToPlaylist:) keyEquivalent:@""];
    item.submenu = sub;
  }

  /* the information of the song that plays */
  [menu addItemWithTitle:@"View File Info…" action:@selector(showSongInfo:) keyEquivalent:@""];

  /* the windows of the player */
  {
    NSMenuItem *item = [menu addItemWithTitle:@"Windows" action:nil keyEquivalent:@""];

    NSMenu *sub = [[NSMenu alloc] init];
    [sub addItemWithTitle:@"Playlist" action:@selector(togglePlaylist:) keyEquivalent:@""];
    [sub addItemWithTitle:@"Equalizer" action:@selector(toggleEqualizer:) keyEquivalent:@""];
    [sub addItemWithTitle:@"Video" action:@selector(toggleVideo:) keyEquivalent:@""];

    item.submenu = sub;
  }

  /* the options of the player */
  {
    NSMenuItem *item = [menu addItemWithTitle:@"Options" action:nil keyEquivalent:@""];

    NSMenu *sub = [[NSMenu alloc] init];

    [sub addItemWithTitle:@"Preferences…" action:@selector(showPreferences:) keyEquivalent:@""];

    /* the skins of the player */
    {
      NSMenuItem *skins = [sub addItemWithTitle:@"Skins" action:nil keyEquivalent:@""];
      NSMenu *skinsMenu = [[NSMenu alloc] init];

      [skinsMenu addItemWithTitle:@"Skin Browser…" action:@selector(showSkinBrowser:) keyEquivalent:@""];
      [skinsMenu addItemWithTitle:@"Get More Skins" action:@selector(getMoreSkins:) keyEquivalent:@""];

      skins.submenu = skinsMenu;
    }

    [sub addItem:[NSMenuItem separatorItem]];

    NSMenuItem *elapsed = [sub addItemWithTitle:@"Time Elapsed"
                                         action:@selector(toggleTimeLeft:)
                                  keyEquivalent:@""];
    NSMenuItem *remaining = [sub addItemWithTitle:@"Time Remaining"
                                            action:@selector(toggleTimeLeft:)
                                     keyEquivalent:@""];
    [sub addItem:[NSMenuItem separatorItem]];

    NSMenuItem *alwaysOnTop = [sub addItemWithTitle:@"Always On Top"
                                             action:@selector(toggleAlwaysOnTop:)
                                      keyEquivalent:@""];
    NSMenuItem *doubleSize = [sub addItemWithTitle:@"Double Size"
                                             action:@selector(toggleDoubleSize:)
                                      keyEquivalent:@""];
    NSMenuItem *easyMove = [sub addItemWithTitle:@"EasyMove"
                                           action:@selector(toggleEasyMove:)
                                    keyEquivalent:@""];

    [sub addItem:[NSMenuItem separatorItem]];

    NSMenuItem *repeat = [sub addItemWithTitle:@"Repeat"
                                          action:@selector(toggleRepeat:)
                                   keyEquivalent:@""];
    NSMenuItem *shuffle = [sub addItemWithTitle:@"Shuffle"
                                           action:@selector(toggleShuffle:)
                                    keyEquivalent:@""];
    NSMenuItem *manualAdvance = [sub addItemWithTitle:@"Manual Advance"
                                                action:@selector(toggleManualAdvance:)
                                         keyEquivalent:@""];

    item.submenu = sub;

    /* the switches of the player show what they are set to */
    if (window)
    {
      SkinState *state = window->getSkin()->getState();
      elapsed.state = state->timeLeftMode ? NSControlStateValueOff : NSControlStateValueOn;
      remaining.state = state->timeLeftMode ? NSControlStateValueOn : NSControlStateValueOff;
      alwaysOnTop.state = window->isAlwaysOnTop() ? NSControlStateValueOn : NSControlStateValueOff;
      doubleSize.state = state->doubleSize ? NSControlStateValueOn : NSControlStateValueOff;
      easyMove.state = state->easyMove ? NSControlStateValueOn : NSControlStateValueOff;
      repeat.state = state->repeat ? NSControlStateValueOn : NSControlStateValueOff;
      shuffle.state = state->shuffle ? NSControlStateValueOn : NSControlStateValueOff;
      manualAdvance.state = state->manualAdvance ? NSControlStateValueOn : NSControlStateValueOff;
    }
  }

  /* the songs of the player */
  {
    NSMenuItem *item = [menu addItemWithTitle:@"Playback" action:nil keyEquivalent:@""];

    NSMenu *sub = [[NSMenu alloc] init];
    [sub addItemWithTitle:@"Previous" action:@selector(previousSong:) keyEquivalent:@"z"];
    [sub addItemWithTitle:@"Play" action:@selector(playSong:) keyEquivalent:@"x"];
    [sub addItemWithTitle:@"Pause" action:@selector(pauseSong:) keyEquivalent:@"c"];
    [sub addItemWithTitle:@"Stop" action:@selector(stopSong:) keyEquivalent:@"v"];
    [sub addItemWithTitle:@"Next" action:@selector(nextSong:) keyEquivalent:@"b"];
    [sub addItem:[NSMenuItem separatorItem]];

    /* the keys that are held down change what the buttons do */
    NSMenuItem *fadeout = [sub addItemWithTitle:@"Stop With Fadeout"
                                          action:@selector(stopWithFadeout:)
                                   keyEquivalent:@"v"];
    fadeout.keyEquivalentModifierMask = NSEventModifierFlagShift;

    NSMenuItem *after = [sub addItemWithTitle:@"Stop After Current"
                                        action:@selector(toggleStopAfterCurrent:)
                                 keyEquivalent:@"v"];
    after.keyEquivalentModifierMask = NSEventModifierFlagControl;

    [sub addItemWithTitle:@"Back 5 Seconds" action:@selector(backFiveSeconds:) keyEquivalent:@""];
    [sub addItemWithTitle:@"Forward 5 Seconds" action:@selector(forwardFiveSeconds:) keyEquivalent:@""];

    NSMenuItem *start = [sub addItemWithTitle:@"Start of List"
                                        action:@selector(startOfList:)
                                 keyEquivalent:@"z"];
    start.keyEquivalentModifierMask = NSEventModifierFlagControl;

    NSMenuItem *end = [sub addItemWithTitle:@"End of List"
                                      action:@selector(endOfList:)
                               keyEquivalent:@"b"];
    end.keyEquivalentModifierMask = NSEventModifierFlagControl;

    [sub addItemWithTitle:@"10 Tracks Back" action:@selector(tenTracksBack:) keyEquivalent:@""];
    [sub addItemWithTitle:@"10 Tracks Forward" action:@selector(tenTracksForward:) keyEquivalent:@""];
    [sub addItem:[NSMenuItem separatorItem]];
    [sub addItemWithTitle:@"Jump to Time…" action:@selector(jumpToTime:) keyEquivalent:@""];
    [sub addItemWithTitle:@"Jump to File…" action:@selector(jumpToFile:) keyEquivalent:@""];

    item.submenu = sub;
  }

  /* the sound of the player is shown in the window */
  {
    NSMenuItem *item = [menu addItemWithTitle:@"Visualization" action:nil keyEquivalent:@""];

    NSMenu *sub = [[NSMenu alloc] init];
    [sub addItemWithTitle:@"Off" action:@selector(setVisualisationOff:) keyEquivalent:@""];
    [sub addItemWithTitle:@"Spectrum Analyser" action:@selector(setVisualisationSpectrum:) keyEquivalent:@""];
    [sub addItemWithTitle:@"Oscilloscope" action:@selector(setVisualisationOscilloscope:) keyEquivalent:@""];

    item.submenu = sub;
  }

  /* the list of the songs */
  {
    NSMenuItem *item = [menu addItemWithTitle:@"Playlist" action:nil keyEquivalent:@""];

    NSMenu *sub = [[NSMenu alloc] init];
    [sub addItemWithTitle:@"Open Playlist…" action:@selector(openPlaylistFile:) keyEquivalent:@""];
    [sub addItemWithTitle:@"Save Playlist…" action:@selector(savePlaylistFile:) keyEquivalent:@""];

    item.submenu = sub;
  }

  /*
    The bookmarks of the player.  The songs that are kept for later are
    in them.
  */
  {
    NSMenuItem *item = [menu addItemWithTitle:@"Bookmarks" action:nil keyEquivalent:@""];

    NSMenu *sub = [[NSMenu alloc] init];
    [sub addItemWithTitle:@"Edit Bookmarks…" action:@selector(editBookmarks:) keyEquivalent:@""];
    [sub addItemWithTitle:@"Add Current as Bookmark" action:@selector(addCurrentBookmark:) keyEquivalent:@""];

    /* the bookmarks that are in the file */
    if (window)
    {
      std::vector<Bookmark> bookmarks = window->getBookmarks();

      if (!bookmarks.empty())
      {
        [sub addItem:[NSMenuItem separatorItem]];

        for (size_t i = 0; i < bookmarks.size(); i++)
        {
          NSString *title = nsStringFromWide(bookmarks[i].title);
          if (!title)
            continue;

          NSMenuItem *entry = [sub addItemWithTitle:title
                                              action:@selector(playBookmark:)
                                       keyEquivalent:@""];

          /* the way to the song is kept with the item of the menu */
          [entry setRepresentedObject:nsStringFromWide(bookmarks[i].file)];
        }
      }
    }

    item.submenu = sub;
  }

  return menu;
}

/*
  The menu of the presets of the equalizer.  It opens under the button
  of the presets of the window of the equalizer.
*/
NSMenu *SkinCreateEqualizerPresetsMenu(SkinEqualizerWindow *window)
{
  NSMenu *menu = [[NSMenu alloc] init];

  /* the presets that are in the file */
  std::vector<std::wstring> names;
  if (window)
    names = window->getPresetNames();

  /* the presets that are loaded */
  NSMenuItem *load = [menu addItemWithTitle:@"Load" action:nil keyEquivalent:@""];
  NSMenu *loadMenu = [[NSMenu alloc] init];

  if (names.empty())
    [loadMenu addItemWithTitle:@"No Presets" action:nil keyEquivalent:@""];
  else
  {
    for (size_t i = 0; i < names.size(); i++)
    {
      NSMenuItem *item = [loadMenu addItemWithTitle:nsStringFromWide(names[i])
                                              action:@selector(loadPreset:)
                                       keyEquivalent:@""];

      /* the name of the preset is kept with the item of the menu */
      [item setRepresentedObject:nsStringFromWide(names[i])];
    }
  }

  [loadMenu addItem:[NSMenuItem separatorItem]];
  [loadMenu addItemWithTitle:@"Default" action:@selector(loadDefaultPreset:) keyEquivalent:@""];

  /* the bands of the equalizer are read out of a file of the client of
     windows */
  [loadMenu addItem:[NSMenuItem separatorItem]];
  [loadMenu addItemWithTitle:@"From EQF…" action:@selector(loadFromFile:) keyEquivalent:@""];

  load.submenu = loadMenu;

  /* the presets that are saved */
  NSMenuItem *save = [menu addItemWithTitle:@"Save" action:nil keyEquivalent:@""];
  NSMenu *saveMenu = [[NSMenu alloc] init];
  [saveMenu addItemWithTitle:@"Save As…" action:@selector(savePresetAs:) keyEquivalent:@""];
  [saveMenu addItemWithTitle:@"Auto-load Preset…" action:@selector(saveSongPreset:) keyEquivalent:@""];
  [saveMenu addItemWithTitle:@"Default" action:@selector(saveDefaultPreset:) keyEquivalent:@""];

  /* the bands of the equalizer are written into a file of the client of
     windows */
  [saveMenu addItem:[NSMenuItem separatorItem]];
  [saveMenu addItemWithTitle:@"To EQF…" action:@selector(saveToFile:) keyEquivalent:@""];

  save.submenu = saveMenu;

  /* the presets that are taken out */
  NSMenuItem *remove = [menu addItemWithTitle:@"Delete" action:nil keyEquivalent:@""];
  NSMenu *removeMenu = [[NSMenu alloc] init];

  if (names.empty())
    [removeMenu addItemWithTitle:@"No Presets" action:nil keyEquivalent:@""];
  else
  {
    for (size_t i = 0; i < names.size(); i++)
    {
      NSMenuItem *item = [removeMenu addItemWithTitle:nsStringFromWide(names[i])
                                               action:@selector(deletePreset:)
                                        keyEquivalent:@""];

      /* the name of the preset is kept with the item of the menu */
      [item setRepresentedObject:nsStringFromWide(names[i])];
    }
  }

  /* the preset of the song that plays is taken out too */
  [removeMenu addItem:[NSMenuItem separatorItem]];
  [removeMenu addItemWithTitle:@"Auto-load Preset…" action:@selector(deleteSongPreset:) keyEquivalent:@""];

  remove.submenu = removeMenu;

  return menu;
}

/*
  The menu of the list of the songs.  It opens with the right button of
  the mouse.
*/
NSMenu *SkinCreatePlaylistMenu(SkinPlaylistWindow *window)
{
  NSMenu *menu = [[NSMenu alloc] init];

  [menu addItemWithTitle:@"Play Item(s)" action:@selector(playSelectedSongs:) keyEquivalent:@""];
  [menu addItemWithTitle:@"Show Playing Song" action:@selector(showPlayingSong:) keyEquivalent:@""];
  [menu addItem:[NSMenuItem separatorItem]];
  [menu addItemWithTitle:@"Remove Item(s)" action:@selector(removeSelectedSongs:) keyEquivalent:@""];
  [menu addItemWithTitle:@"Crop Files" action:@selector(cropSelectedSongs:) keyEquivalent:@""];
  [menu addItem:[NSMenuItem separatorItem]];

  /* the songs that are chosen are moved up or down in the list */
  [menu addItemWithTitle:@"Move Up" action:@selector(movePlaylistSongsUp:) keyEquivalent:@""];
  [menu addItemWithTitle:@"Move Down" action:@selector(movePlaylistSongsDown:) keyEquivalent:@""];
  [menu addItem:[NSMenuItem separatorItem]];

  [menu addItemWithTitle:@"Edit Metadata for Selection…" action:@selector(editSongMetadata:) keyEquivalent:@""];
  [menu addItemWithTitle:@"View File Info…" action:@selector(showSongInfo:) keyEquivalent:@""];
  [menu addItemWithTitle:@"Playlist Entry…" action:@selector(editPlaylistEntry:) keyEquivalent:@""];

  /* the songs that are chosen are kept for later */
  [menu addItemWithTitle:@"Bookmark Item(s)" action:@selector(bookmarkSongs:) keyEquivalent:@""];

  [menu addItem:[NSMenuItem separatorItem]];

  /* the rates the songs can be given */
  NSMenuItem *rate = [menu addItemWithTitle:@"Rate Items" action:nil keyEquivalent:@""];
  NSMenu *rateMenu = [[NSMenu alloc] init];
  for (int i = 5; i >= 0; i--)
  {
    NSMenuItem *item = [rateMenu addItemWithTitle:[NSString stringWithFormat:@"%d Stars", i]
                                            action:@selector(rateSongs:)
                                     keyEquivalent:@""];

    /* the rate is kept with the item of the menu */
    [item setRepresentedObject:[NSString stringWithFormat:@"%d", i]];
  }
  rate.submenu = rateMenu;

  [menu addItem:[NSMenuItem separatorItem]];

  /* the names of the songs of the list are made bigger or smaller */
  [menu addItemWithTitle:@"Font Bigger" action:@selector(biggerPlaylistFont:) keyEquivalent:@""];
  [menu addItemWithTitle:@"Font Smaller" action:@selector(smallerPlaylistFont:) keyEquivalent:@""];
  [menu addItemWithTitle:@"Font Reset" action:@selector(resetPlaylistFont:) keyEquivalent:@""];

  [menu addItem:[NSMenuItem separatorItem]];

  [menu addItemWithTitle:@"Explore Item(s) Folder" action:@selector(exploreSongFolder:) keyEquivalent:@""];

  return menu;
}

/*
  The menu of the button that adds songs to the list.
*/
NSMenu *SkinCreatePlaylistAddMenu()
{
  NSMenu *menu = [[NSMenu alloc] init];

  [menu addItemWithTitle:@"Add File(s)" action:@selector(addFilesToPlaylist:) keyEquivalent:@""];
  [menu addItemWithTitle:@"Add Folder" action:@selector(addFolderToPlaylist:) keyEquivalent:@""];
  [menu addItemWithTitle:@"Add URL" action:@selector(addUrlToPlaylist:) keyEquivalent:@""];

  return menu;
}

/*
  The menu of the button that takes songs out of the list.  The things
  that are done with the files of the songs are in a menu of their own.
*/
NSMenu *SkinCreatePlaylistRemoveMenu()
{
  NSMenu *menu = [[NSMenu alloc] init];

  [menu addItemWithTitle:@"Remove Selected" action:@selector(removeSelectedSongs:) keyEquivalent:@""];
  [menu addItemWithTitle:@"Crop Selected" action:@selector(cropSelectedSongs:) keyEquivalent:@""];
  [menu addItemWithTitle:@"Clear Playlist" action:@selector(clearPlaylist:) keyEquivalent:@""];

  NSMenuItem *files = [menu addItemWithTitle:@"Remove…" action:nil keyEquivalent:@""];
  files.submenu = SkinCreatePlaylistRemoveFilesMenu();

  return menu;
}

/*
  The menu of the things that are done with the files of the songs.
*/
NSMenu *SkinCreatePlaylistRemoveFilesMenu()
{
  NSMenu *menu = [[NSMenu alloc] init];

  [menu addItemWithTitle:@"Remove Missing Files from Playlist" action:@selector(removeMissingSongs:) keyEquivalent:@""];
  [menu addItemWithTitle:@"Remove Duplicate Entries" action:@selector(removeDuplicateSongs:) keyEquivalent:@""];
  [menu addItemWithTitle:@"Physically Remove Selected File(s)" action:@selector(removeSongFiles:) keyEquivalent:@""];

  return menu;
}

/*
  The menu of the button that chooses the songs of the list.
*/
NSMenu *SkinCreatePlaylistSelectMenu()
{
  NSMenu *menu = [[NSMenu alloc] init];

  [menu addItemWithTitle:@"Select All" action:@selector(selectAllSongs:) keyEquivalent:@""];
  [menu addItemWithTitle:@"Select None" action:@selector(selectNoneSongs:) keyEquivalent:@""];
  [menu addItemWithTitle:@"Invert Selection" action:@selector(invertPlaylistSelection:) keyEquivalent:@""];

  return menu;
}

/*
  The menu of the button that does the other things with the list.  It
  has the information of the songs, the ways the songs can be put in
  order and the other things that are done with the list.
*/
NSMenu *SkinCreatePlaylistMiscMenu()
{
  NSMenu *menu = [[NSMenu alloc] init];

  NSMenuItem *info = [menu addItemWithTitle:@"File Info" action:nil keyEquivalent:@""];
  info.submenu = SkinCreatePlaylistFileInfoMenu();

  NSMenuItem *sort = [menu addItemWithTitle:@"Sort" action:nil keyEquivalent:@""];
  sort.submenu = SkinCreatePlaylistSortMenu();

  NSMenuItem *other = [menu addItemWithTitle:@"Misc" action:nil keyEquivalent:@""];
  other.submenu = SkinCreatePlaylistMiscOptionsMenu();

  return menu;
}

/*
  The menu of the information of the songs that are chosen.
*/
NSMenu *SkinCreatePlaylistFileInfoMenu()
{
  NSMenu *menu = [[NSMenu alloc] init];

  [menu addItemWithTitle:@"File Info…" action:@selector(showSongInfo:) keyEquivalent:@""];
  [menu addItemWithTitle:@"Playlist Entry…" action:@selector(editPlaylistEntry:) keyEquivalent:@""];

  return menu;
}

/*
  The menu of the ways the songs of the list can be put in order.
*/
NSMenu *SkinCreatePlaylistSortMenu()
{
  NSMenu *menu = [[NSMenu alloc] init];

  [menu addItemWithTitle:@"Sort by Title" action:@selector(sortPlaylistByTitle:) keyEquivalent:@""];
  [menu addItemWithTitle:@"Sort by Artist" action:@selector(sortPlaylistByArtist:) keyEquivalent:@""];
  [menu addItemWithTitle:@"Sort by Album" action:@selector(sortPlaylistByAlbum:) keyEquivalent:@""];
  [menu addItemWithTitle:@"Sort by Rating" action:@selector(sortPlaylistByRating:) keyEquivalent:@""];
  [menu addItem:[NSMenuItem separatorItem]];
  [menu addItemWithTitle:@"Sort by File Name" action:@selector(sortPlaylistByFile:) keyEquivalent:@""];
  [menu addItemWithTitle:@"Sort by Path and File Name" action:@selector(sortPlaylistByPath:) keyEquivalent:@""];
  [menu addItem:[NSMenuItem separatorItem]];
  [menu addItemWithTitle:@"Reverse List" action:@selector(reversePlaylist:) keyEquivalent:@""];
  [menu addItemWithTitle:@"Randomize List" action:@selector(randomizePlaylist:) keyEquivalent:@""];

  return menu;
}

/*
  The menu of the other things that are done with the list.
*/
NSMenu *SkinCreatePlaylistMiscOptionsMenu()
{
  NSMenu *menu = [[NSMenu alloc] init];

  [menu addItemWithTitle:@"Generate HTML Playlist" action:@selector(generateHtmlPlaylist:) keyEquivalent:@""];
  [menu addItem:[NSMenuItem separatorItem]];
  [menu addItemWithTitle:@"Rebuild Titles on Selection" action:@selector(rebuildSongTitles:) keyEquivalent:@""];

  return menu;
}

/*
  The menu of the button that opens the options of the list: the list of
  the songs is written in a file and read from one.
*/
NSMenu *SkinCreatePlaylistListMenu()
{
  NSMenu *menu = [[NSMenu alloc] init];

  [menu addItemWithTitle:@"Open Playlist…" action:@selector(openPlaylistFile:) keyEquivalent:@""];
  [menu addItemWithTitle:@"Save Playlist…" action:@selector(savePlaylistFile:) keyEquivalent:@""];
  [menu addItemWithTitle:@"New Playlist (Clear)" action:@selector(clearPlaylist:) keyEquivalent:@""];

  return menu;
}

/*
  The menu of the options of the player.  It opens with the right button
  of the mouse on the button of the options of the clutter bar, the same
  way the client of windows opens it.
*/
NSMenu *SkinCreateOptionsMenu(SkinWindow *window)
{
  NSMenu *menu = [[NSMenu alloc] init];

  [menu addItemWithTitle:@"Preferences..." action:@selector(showPreferences:) keyEquivalent:@","];

  /* the skins of the player */
  {
    NSMenu *skins = [[NSMenu alloc] init];
    [skins addItemWithTitle:@"Skin Browser..." action:@selector(showSkinBrowser:) keyEquivalent:@""];
    [menu addItemWithTitle:@"Skins" action:nil keyEquivalent:@""];
    [[menu itemAtIndex:[menu numberOfItems] - 1] setSubmenu:skins];
  }

  [menu addItem:[NSMenuItem separatorItem]];

  NSMenuItem *elapsed = [menu addItemWithTitle:@"Time Elapsed"
                                         action:@selector(toggleTimeLeft:)
                                  keyEquivalent:@""];
  NSMenuItem *remaining = [menu addItemWithTitle:@"Time Remaining"
                                            action:@selector(toggleTimeLeft:)
                                     keyEquivalent:@""];

  [menu addItem:[NSMenuItem separatorItem]];

  NSMenuItem *alwaysOnTop = [menu addItemWithTitle:@"Always On Top"
                                             action:@selector(toggleAlwaysOnTop:)
                                      keyEquivalent:@""];
  NSMenuItem *doubleSize = [menu addItemWithTitle:@"Double Size"
                                             action:@selector(toggleDoubleSize:)
                                      keyEquivalent:@""];
  NSMenuItem *easyMove = [menu addItemWithTitle:@"EasyMove"
                                           action:@selector(toggleEasyMove:)
                                    keyEquivalent:@""];

  [menu addItem:[NSMenuItem separatorItem]];

  NSMenuItem *repeat = [menu addItemWithTitle:@"Repeat"
                                         action:@selector(toggleRepeat:)
                                  keyEquivalent:@""];
  NSMenuItem *shuffle = [menu addItemWithTitle:@"Shuffle"
                                          action:@selector(toggleShuffle:)
                                   keyEquivalent:@""];

  if (window)
  {
    SkinState *state = window->getSkin()->getState();
    elapsed.state = state->timeLeftMode ? NSControlStateValueOff : NSControlStateValueOn;
    remaining.state = state->timeLeftMode ? NSControlStateValueOn : NSControlStateValueOff;
    alwaysOnTop.state = window->isAlwaysOnTop() ? NSControlStateValueOn : NSControlStateValueOff;
    doubleSize.state = state->doubleSize ? NSControlStateValueOn : NSControlStateValueOff;
    easyMove.state = state->easyMove ? NSControlStateValueOn : NSControlStateValueOff;
    repeat.state = state->repeat ? NSControlStateValueOn : NSControlStateValueOff;
    shuffle.state = state->shuffle ? NSControlStateValueOn : NSControlStateValueOff;
  }

  return menu;
}

/*
  The menu of the time of the song.  It opens with the right button of
  the mouse on the time.
*/
NSMenu *SkinCreateTimeMenu(SkinWindow *window)
{
  NSMenu *menu = [[NSMenu alloc] init];

  NSMenuItem *elapsed = [menu addItemWithTitle:@"Time Elapsed"
                                         action:@selector(toggleTimeLeft:)
                                  keyEquivalent:@""];
  NSMenuItem *remaining = [menu addItemWithTitle:@"Time Remaining"
                                            action:@selector(toggleTimeLeft:)
                                     keyEquivalent:@""];

  if (window)
  {
    SkinState *state = window->getSkin()->getState();
    elapsed.state = state->timeLeftMode ? NSControlStateValueOff : NSControlStateValueOn;
    remaining.state = state->timeLeftMode ? NSControlStateValueOn : NSControlStateValueOff;
  }

  return menu;
}

/*
  The menu of the name of the song.  It opens with the right button of
  the mouse on the name.
*/
NSMenu *SkinCreateSongTitleMenu(SkinWindow *window)
{
  NSMenu *menu = [[NSMenu alloc] init];

  [menu addItemWithTitle:@"View File Info…" action:@selector(showSongInfo:) keyEquivalent:@""];
  [menu addItemWithTitle:@"Jump to File…" action:@selector(jumpToFile:) keyEquivalent:@""];
  [menu addItemWithTitle:@"Jump to Time…" action:@selector(jumpToTime:) keyEquivalent:@""];
  [menu addItemWithTitle:@"Autoscroll Songname" action:@selector(toggleAutoScroll:) keyEquivalent:@""];
  [menu addItem:[NSMenuItem separatorItem]];

  /* the rate that is given to the song */
  NSMenuItem *rating = [menu addItemWithTitle:@"Rating" action:nil keyEquivalent:@""];
  NSMenu *ratingMenu = [[NSMenu alloc] init];

  for (int i = 5; i >= 1; i--)
  {
    NSString *stars = @"";
    for (int j = 0; j < i; j++)
      stars = [stars stringByAppendingString:@"*"];

    NSMenuItem *item = [ratingMenu addItemWithTitle:stars
                                             action:@selector(rateCurrentSong:)
                                      keyEquivalent:@""];

    /* the rate is kept with the item of the menu */
    [item setRepresentedObject:[NSString stringWithFormat:@"%d", i]];
  }

  [ratingMenu addItemWithTitle:@"No Rating" action:@selector(rateCurrentSong:) keyEquivalent:@""];
  rating.submenu = ratingMenu;

  return menu;
}

/*
  The menu of the sound of the player.  It opens with the right button of
  the mouse on the place of the sound.

  The plugins of the visualiser that are in the directory of the plugins
  are in the menu as well.
*/
NSMenu *SkinCreateVisualisationMenu(SkinWindow *window)
{
  NSMenu *menu = [[NSMenu alloc] init];

  [menu addItemWithTitle:@"Off" action:@selector(setVisualisationOff:) keyEquivalent:@""];
  [menu addItemWithTitle:@"Spectrum Analyser" action:@selector(setVisualisationSpectrum:) keyEquivalent:@""];
  [menu addItemWithTitle:@"Oscilloscope" action:@selector(setVisualisationOscilloscope:) keyEquivalent:@""];

  /* the plugins of the visualiser that are in the directory of them */
  std::vector<std::wstring> plugins;

  if (window && window->getPlayback())
    plugins = window->getPlayback()->listVisPlugins();

  if (!plugins.empty())
  {
    [menu addItem:[NSMenuItem separatorItem]];

    /*
      The plugin of the visualiser is let go of and taken up again, and
      it is told to show its own window of settings.
    */
    [menu addItemWithTitle:@"Start/Stop plug-in" action:@selector(toggleVisPlugin:) keyEquivalent:@""];
    [menu addItemWithTitle:@"Configure plug-in..." action:@selector(configureVisPlugin:) keyEquivalent:@""];
    [menu addItem:[NSMenuItem separatorItem]];

    for (size_t i = 0; i < plugins.size(); i++)
    {
      std::string narrow;
      for (size_t at = 0; plugins[i][at]; at++)
        narrow += (char)(plugins[i][at] & 0xFF);

      NSMenuItem *item = [menu addItemWithTitle:nsStringFromNarrow(narrow)
                                         action:@selector(setVisPlugin:)
                                  keyEquivalent:@""];

      /* the name of the plugin is kept with the item of the menu */
      [item setRepresentedObject:nsStringFromNarrow(narrow)];
    }
  }

  return menu;
}

/*
  The menu of a button of the transport.  It opens with the right button
  of the mouse on the button.
*/
NSMenu *SkinCreateButtonMenu(SkinWindow *window, int button)
{
  NSMenu *menu = [[NSMenu alloc] init];

  switch (button)
  {
    case 0:
      [menu addItemWithTitle:@"Previous" action:@selector(previousSong:) keyEquivalent:@""];
      [menu addItemWithTitle:@"Back 5 Seconds" action:@selector(backFiveSeconds:) keyEquivalent:@""];
      [menu addItemWithTitle:@"10 Tracks Back" action:@selector(tenTracksBack:) keyEquivalent:@""];
      [menu addItemWithTitle:@"Start of List" action:@selector(startOfList:) keyEquivalent:@""];
      break;

    case 1:
      [menu addItemWithTitle:@"Play" action:@selector(playSong:) keyEquivalent:@""];
      break;

    case 2:
      [menu addItemWithTitle:@"Pause" action:@selector(pauseSong:) keyEquivalent:@""];
      break;

    case 3:
      [menu addItemWithTitle:@"Stop" action:@selector(stopSong:) keyEquivalent:@""];
      [menu addItemWithTitle:@"Stop w/ Fadeout" action:@selector(stopWithFadeout:) keyEquivalent:@""];
      [menu addItemWithTitle:@"Stop After Current" action:@selector(toggleStopAfterCurrent:) keyEquivalent:@""];
      break;

    case 4:
      [menu addItemWithTitle:@"Next" action:@selector(nextSong:) keyEquivalent:@""];
      [menu addItemWithTitle:@"Forward 5 Seconds" action:@selector(forwardFiveSeconds:) keyEquivalent:@""];
      [menu addItemWithTitle:@"10 Tracks Forward" action:@selector(tenTracksForward:) keyEquivalent:@""];
      [menu addItemWithTitle:@"End of List" action:@selector(endOfList:) keyEquivalent:@""];
      break;
  	default:
  		break;
  }

  return menu;
}

/*
  The menu of the button that opens the files.
*/
NSMenu *SkinCreateEjectMenu()
{
  NSMenu *menu = [[NSMenu alloc] init];

  [menu addItemWithTitle:@"Open File(s)…" action:@selector(openFile:) keyEquivalent:@""];
  [menu addItemWithTitle:@"Open Folder…" action:@selector(openFolder:) keyEquivalent:@""];
  [menu addItemWithTitle:@"Open URL…" action:@selector(openUrl:) keyEquivalent:@""];

  return menu;
}

/*
  The menu of the switch of the shuffle.
*/
NSMenu *SkinCreateShuffleMenu(SkinWindow *window)
{
  NSMenu *menu = [[NSMenu alloc] init];

  NSMenuItem *shuffle = [menu addItemWithTitle:@"Shuffle"
                                          action:@selector(toggleShuffle:)
                                   keyEquivalent:@""];

  if (window)
    shuffle.state = window->getSkin()->getState()->shuffle ? NSControlStateValueOn : NSControlStateValueOff;

  return menu;
}

/*
  The menu of the switch of the repeat.
*/
NSMenu *SkinCreateRepeatMenu(SkinWindow *window)
{
  NSMenu *menu = [[NSMenu alloc] init];

  NSMenuItem *repeat = [menu addItemWithTitle:@"Repeat"
                                         action:@selector(toggleRepeat:)
                                  keyEquivalent:@""];
  NSMenuItem *manualAdvance = [menu addItemWithTitle:@"Manual Playlist Advance"
                                                action:@selector(toggleManualAdvance:)
                                         keyEquivalent:@""];

  if (window)
  {
    SkinState *state = window->getSkin()->getState();
    repeat.state = state->repeat ? NSControlStateValueOn : NSControlStateValueOff;
    manualAdvance.state = state->manualAdvance ? NSControlStateValueOn : NSControlStateValueOff;
  }

  return menu;
}

/*
  The menu of the place of the song.  It opens with the right button of
  the mouse on the bar of the place of the song.
*/
NSMenu *SkinCreateSeekMenu(SkinWindow *window)
{
  (void)window;

  NSMenu *menu = [[NSMenu alloc] init];

  [menu addItemWithTitle:@"Jump to Time…" action:@selector(jumpToTime:) keyEquivalent:@""];
  [menu addItemWithTitle:@"Rewind 5 Seconds" action:@selector(backFiveSeconds:) keyEquivalent:@""];
  [menu addItemWithTitle:@"Forward 5 Seconds" action:@selector(forwardFiveSeconds:) keyEquivalent:@""];

  return menu;
}

/*
  The menu of the button of the equalizer.
*/
NSMenu *SkinCreateEqualizerButtonMenu(SkinWindow *window)
{
  NSMenu *menu = [[NSMenu alloc] init];

  NSMenuItem *equalizer = [menu addItemWithTitle:@"Equalizer"
                                           action:@selector(toggleEqualizer:)
                                    keyEquivalent:@""];

  if (window)
    equalizer.state = window->getSkin()->getState()->eqOpen ? NSControlStateValueOn : NSControlStateValueOff;

  return menu;
}

/*
  The menu of the button of the list of the songs.
*/
NSMenu *SkinCreatePlaylistButtonMenu(SkinWindow *window)
{
  NSMenu *menu = [[NSMenu alloc] init];

  NSMenuItem *playlist = [menu addItemWithTitle:@"Playlist"
                                          action:@selector(togglePlaylist:)
                                   keyEquivalent:@""];

  if (window)
    playlist.state = window->getSkin()->getState()->plOpen ? NSControlStateValueOn : NSControlStateValueOff;

  return menu;
}

/*
  The menu of the windows of the player.  The files, the songs and the
  windows of the player are opened from it.

  It is made here, apart from the player, so that it can be looked at
  without a window.
*/
NSMenu *SkinCreateAppMenu(SkinWindow *window)
{
  NSMenu *mainMenu = [[NSMenu alloc] init];

  /* the files of the player */
  {
    NSMenuItem *item = [[NSMenuItem alloc] init];
    [item setTitle:@"File"];

    NSMenu *menu = [[NSMenu alloc] init];
    [menu addItemWithTitle:@"New Playlist (Clear)" action:@selector(clearPlaylist:) keyEquivalent:@"n"];
    [menu addItemWithTitle:@"Open File..." action:@selector(openFile:) keyEquivalent:@"l"];
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItemWithTitle:@"Add Files to Playlist..." action:@selector(addFilesToPlaylist:) keyEquivalent:@""];
    [menu addItemWithTitle:@"Add Folder to Playlist..." action:@selector(addFolderToPlaylist:) keyEquivalent:@""];
    [menu addItemWithTitle:@"Add URL to Playlist..." action:@selector(addUrlToPlaylist:) keyEquivalent:@""];
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItemWithTitle:@"Load Playlist..." action:@selector(openPlaylistFile:) keyEquivalent:@"o"];
    [menu addItemWithTitle:@"Save Playlist As..." action:@selector(savePlaylistFile:) keyEquivalent:@"s"];

    [item setSubmenu:menu];
    [mainMenu addItem:item];
  }

  /* the windows of the player */
  {
    NSMenuItem *item = [[NSMenuItem alloc] init];
    [item setTitle:@"View"];

    NSMenu *menu = [[NSMenu alloc] init];
    [menu addItemWithTitle:@"Playlist Editor" action:@selector(togglePlaylist:) keyEquivalent:@"p"];
    [menu addItemWithTitle:@"Equalizer" action:@selector(toggleEqualizer:) keyEquivalent:@"e"];
    [menu addItemWithTitle:@"Video" action:@selector(toggleVideo:) keyEquivalent:@""];
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItemWithTitle:@"Roll Up Playlist" action:@selector(togglePlaylistShade:) keyEquivalent:@""];
    [menu addItemWithTitle:@"Roll Up Equalizer" action:@selector(toggleEqualizerShade:) keyEquivalent:@""];
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItemWithTitle:@"File Info" action:@selector(showSongInfo:) keyEquivalent:@""];
    [menu addItemWithTitle:@"Bookmarks" action:@selector(editBookmarks:) keyEquivalent:@""];

    [item setSubmenu:menu];
    [mainMenu addItem:item];
  }

  /* the songs of the player */
  {
    NSMenuItem *item = [[NSMenuItem alloc] init];
    [item setTitle:@"Playback"];

    NSMenu *menu = [[NSMenu alloc] init];
    [menu addItemWithTitle:@"Previous" action:@selector(previousSong:) keyEquivalent:@"z"];
    [menu addItemWithTitle:@"Play" action:@selector(playSong:) keyEquivalent:@"x"];
    [menu addItemWithTitle:@"Pause" action:@selector(pauseSong:) keyEquivalent:@"c"];
    [menu addItemWithTitle:@"Stop" action:@selector(stopSong:) keyEquivalent:@"v"];
    [menu addItemWithTitle:@"Next" action:@selector(nextSong:) keyEquivalent:@"b"];
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItemWithTitle:@"Stop With Fadeout" action:@selector(stopWithFadeout:) keyEquivalent:@""];
    [menu addItemWithTitle:@"Stop After Current" action:@selector(toggleStopAfterCurrent:) keyEquivalent:@""];
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItemWithTitle:@"Back 5 Seconds" action:@selector(backFiveSeconds:) keyEquivalent:@""];
    [menu addItemWithTitle:@"Forward 5 Seconds" action:@selector(forwardFiveSeconds:) keyEquivalent:@""];
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItemWithTitle:@"Start of List" action:@selector(startOfList:) keyEquivalent:@""];
    [menu addItemWithTitle:@"End of List" action:@selector(endOfList:) keyEquivalent:@""];
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItemWithTitle:@"10 Tracks Back" action:@selector(tenTracksBack:) keyEquivalent:@""];
    [menu addItemWithTitle:@"10 Tracks Forward" action:@selector(tenTracksForward:) keyEquivalent:@""];
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItemWithTitle:@"Jump to Time..." action:@selector(jumpToTime:) keyEquivalent:@""];
    [menu addItemWithTitle:@"Jump to File..." action:@selector(jumpToFile:) keyEquivalent:@""];
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItemWithTitle:@"Volume Up" action:@selector(volumeUp:) keyEquivalent:@""];
    [menu addItemWithTitle:@"Volume Down" action:@selector(volumeDown:) keyEquivalent:@""];

    [item setSubmenu:menu];
    [mainMenu addItem:item];
  }

  /* the sound of the player */
  {
    NSMenuItem *item = [[NSMenuItem alloc] init];
    [item setTitle:@"Visualizations"];

    NSMenu *menu = [[NSMenu alloc] init];
    [menu addItemWithTitle:@"Off" action:@selector(setVisualisationOff:) keyEquivalent:@""];
    [menu addItemWithTitle:@"Spectrum Analyser" action:@selector(setVisualisationSpectrum:) keyEquivalent:@""];
    [menu addItemWithTitle:@"Oscilloscope" action:@selector(setVisualisationOscilloscope:) keyEquivalent:@""];

    /* the plugins of the visualiser that are in the directory of them */
    {
      std::vector<std::wstring> plugins;

      if (window && window->getPlayback())
        plugins = window->getPlayback()->listVisPlugins();

      if (!plugins.empty())
      {
        [menu addItem:[NSMenuItem separatorItem]];

        /*
          The plugin of the visualiser is let go of and taken up again,
          and it is told to show its own window of settings.
        */
        [menu addItemWithTitle:@"Start/Stop plug-in" action:@selector(toggleVisPlugin:) keyEquivalent:@""];
        [menu addItemWithTitle:@"Configure plug-in..." action:@selector(configureVisPlugin:) keyEquivalent:@""];
        [menu addItem:[NSMenuItem separatorItem]];

        for (size_t i = 0; i < plugins.size(); i++)
        {
          std::string narrow;
          for (size_t at = 0; plugins[i][at]; at++)
            narrow += (char)(plugins[i][at] & 0xFF);

          NSMenuItem *item = [menu addItemWithTitle:nsStringFromNarrow(narrow)
                                             action:@selector(setVisPlugin:)
                                      keyEquivalent:@""];

          [item setRepresentedObject:nsStringFromNarrow(narrow)];
        }
      }
    }

    [item setSubmenu:menu];
    [mainMenu addItem:item];
  }

  /* the options of the player */
  {
    NSMenuItem *item = [[NSMenuItem alloc] init];
    [item setTitle:@"Options"];

    NSMenu *menu = [[NSMenu alloc] init];
    [menu addItemWithTitle:@"Preferences..." action:@selector(showPreferences:) keyEquivalent:@""];
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItemWithTitle:@"Time Left" action:@selector(toggleTimeLeft:) keyEquivalent:@""];
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItemWithTitle:@"Always on Top" action:@selector(toggleAlwaysOnTop:) keyEquivalent:@""];
    [menu addItemWithTitle:@"Double Size" action:@selector(toggleDoubleSize:) keyEquivalent:@""];
    [menu addItemWithTitle:@"EasyMove" action:@selector(toggleEasyMove:) keyEquivalent:@""];
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItemWithTitle:@"Repeat" action:@selector(toggleRepeat:) keyEquivalent:@""];
    [menu addItemWithTitle:@"Shuffle" action:@selector(toggleShuffle:) keyEquivalent:@""];
    [menu addItemWithTitle:@"Manual Advance" action:@selector(toggleManualAdvance:) keyEquivalent:@""];

    [item setSubmenu:menu];
    [mainMenu addItem:item];
  }

  /* the skins of the player */
  {
    NSMenuItem *item = [[NSMenuItem alloc] init];
    [item setTitle:@"Skins"];

    NSMenu *menu = [[NSMenu alloc] init];
    [menu addItemWithTitle:@"Skin Browser..." action:@selector(showSkinBrowser:) keyEquivalent:@""];

    [item setSubmenu:menu];
    [mainMenu addItem:item];
  }

  /*
    The bookmarks of the player.  The songs that are kept for later are
    in them.
  */
  {
    NSMenuItem *item = [[NSMenuItem alloc] init];
    [item setTitle:@"Bookmarks"];

    NSMenu *menu = [[NSMenu alloc] init];
    [menu addItemWithTitle:@"Edit Bookmarks…" action:@selector(editBookmarks:) keyEquivalent:@""];
    [menu addItemWithTitle:@"Add Current as Bookmark" action:@selector(addCurrentBookmark:) keyEquivalent:@""];

    /* the bookmarks that are in the file */
    if (window)
    {
      std::vector<Bookmark> bookmarks = window->getBookmarks();

      if (!bookmarks.empty())
      {
        [menu addItem:[NSMenuItem separatorItem]];

        for (size_t i = 0; i < bookmarks.size(); i++)
        {
          NSString *title = WinampStringFromWide(bookmarks[i].title.c_str(),
                                                  bookmarks[i].title.size());
          if (!title)
            continue;

          NSMenuItem *entry = [menu addItemWithTitle:title
                                               action:@selector(playBookmark:)
                                        keyEquivalent:@""];

          /* the way to the song is kept with the item of the menu */
          [entry setRepresentedObject:WinampStringFromWide(bookmarks[i].file.c_str(),
                                                            bookmarks[i].file.size())];
        }
      }
    }

    [item setSubmenu:menu];
    [mainMenu addItem:item];
  }

  /* the help of the player */
  {
    NSMenuItem *item = [[NSMenuItem alloc] init];
    [item setTitle:@"Help"];

    NSMenu *menu = [[NSMenu alloc] init];
    [menu addItemWithTitle:@"About Winamp" action:@selector(aboutWinamp:) keyEquivalent:@""];

    [item setSubmenu:menu];
    [mainMenu addItem:item];
  }
  return mainMenu;
}

/*
  The menus are taken out of the menu they were made in, for an item of
  a menu can be in one menu only.  The first one is taken out every
  time, so that they stay in the order they were made in.
*/
void SkinInstallAppMenu(NSMenu *bar, NSMenu *menus)
{
  if (!bar || !menus)
    return;

  for (NSInteger at = [menus numberOfItems]; at > 0; at--)
  {
    NSMenuItem *item = [menus itemAtIndex:0];
    [menus removeItemAtIndex:0];
    if (item)
      [bar addItem:item];
  }
}
