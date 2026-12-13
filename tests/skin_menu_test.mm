/*
  Checks the menus of the player.

  The menus of the client of windows have the parts of the player in
  them: the files that are played, the windows of the player, the
  options of it, the transport of it, the sound of it, the skins of it
  and the list of the songs.  The test looks for the parts that the
  client of windows has, so that a menu that loses one of them is
  caught.
*/

#include <stdio.h>
#include <string.h>

#import <AppKit/AppKit.h>

#include "../Src/Winamp/skin/skin_menu.h"

static int g_failures = 0;

static void Check(bool ok, const char *what)
{
  if (!ok)
  {
    printf("FAIL: %s\n", what);
    g_failures++;
  }
  else
    printf("ok: %s\n", what);
}

/*
  The item of the menu with the name of it.
*/
static NSMenuItem *ItemWithTitle(NSMenu *menu, const char *title)
{
  if (!menu)
    return nil;

  NSString *wanted = [NSString stringWithUTF8String:title];
  if (!wanted)
    return nil;

  for (NSMenuItem *item in menu.itemArray)
  {
    if ([item.title isEqualToString:wanted])
      return item;
  }

  return nil;
}

/*
  The item of the menu of the name of it, under the item of the name of
  it.
*/
static NSMenuItem *ItemInSubmenu(NSMenu *menu, const char *section, const char *title)
{
  NSMenuItem *item = ItemWithTitle(menu, section);
  if (!item)
    return nil;

  return ItemWithTitle(item.submenu, title);
}

/*
  The name of the item is in the menu, and the menu has the name of it.
*/
static void HasItem(NSMenu *menu, const char *title, const char *what)
{
  Check(ItemWithTitle(menu, title) != nil, what);
}

/*
  The place of a menu in the view of the window.  The skin is drawn with
  its origin at the top left of the window, while the view has its
  origin at the bottom left, so the place of the menu is turned over.
*/
static void CheckPlace(NSView *view, int x, int y, int scale, CGFloat wantX, CGFloat wantY,
                       const char *what)
{
  NSPoint place = SkinMenuPlace(view, x, y, scale);

  Check(place.x == wantX && place.y == wantY, what);
}

int main()
{
  @autoreleasepool
  {
    /* the menu of the player */
    {
      NSMenu *menu = SkinCreatePlayerMenu(nullptr);
      Check(menu != nil, "the menu of the player is made");

      if (!menu)
        return 1;

      /* the files that are played */
      Check(ItemInSubmenu(menu, "Play", "File…") != nil, "the files are played");
      Check(ItemInSubmenu(menu, "Play", "URL…") != nil, "a place on the network is opened");
      Check(ItemInSubmenu(menu, "Play", "Folder…") != nil, "a folder of songs is opened");

      /* the information of the song that plays */
      HasItem(menu, "View File Info…", "the information of the song is shown");

      /* the windows of the player */
      Check(ItemInSubmenu(menu, "Windows", "Playlist") != nil, "the window of the list of the songs");
      Check(ItemInSubmenu(menu, "Windows", "Equalizer") != nil, "the window of the equalizer");
      Check(ItemInSubmenu(menu, "Windows", "Video") != nil, "the window of the video");

      /* the options of the player */
      Check(ItemInSubmenu(menu, "Options", "Preferences…") != nil, "the window of the settings");
      Check(ItemInSubmenu(menu, "Options", "Skins") != nil, "the skins of the player");
      Check(ItemWithTitle(ItemInSubmenu(menu, "Options", "Skins").submenu, "Skin Browser…") != nil,
            "the window of the skins");
      Check(ItemInSubmenu(menu, "Options", "Time Elapsed") != nil, "the time that is gone");
      Check(ItemInSubmenu(menu, "Options", "Time Remaining") != nil, "the time that is left");
      Check(ItemInSubmenu(menu, "Options", "Always On Top") != nil, "the window is always in front");
      Check(ItemInSubmenu(menu, "Options", "Double Size") != nil, "the window is twice the size");
      Check(ItemInSubmenu(menu, "Options", "EasyMove") != nil, "the window follows the mouse");
      Check(ItemInSubmenu(menu, "Options", "Repeat") != nil, "the list begins again when it is over");
      Check(ItemInSubmenu(menu, "Options", "Shuffle") != nil, "the songs play in a random order");

      /* the transport of the player */
      Check(ItemInSubmenu(menu, "Playback", "Previous") != nil, "the song before");
      Check(ItemInSubmenu(menu, "Playback", "Play") != nil, "the song plays");
      Check(ItemInSubmenu(menu, "Playback", "Pause") != nil, "the song pauses");
      Check(ItemInSubmenu(menu, "Playback", "Stop") != nil, "the song stops");
      Check(ItemInSubmenu(menu, "Playback", "Next") != nil, "the song after");
      Check(ItemInSubmenu(menu, "Playback", "Stop With Fadeout") != nil, "the sound goes down before the song stops");
      Check(ItemInSubmenu(menu, "Playback", "Stop After Current") != nil, "the player stops after the song");
      Check(ItemInSubmenu(menu, "Playback", "Back 5 Seconds") != nil, "the sound goes five seconds back");
      Check(ItemInSubmenu(menu, "Playback", "Forward 5 Seconds") != nil, "the sound goes five seconds forward");
      Check(ItemInSubmenu(menu, "Playback", "Start of List") != nil, "the first song of the list");
      Check(ItemInSubmenu(menu, "Playback", "End of List") != nil, "the last song of the list");
      Check(ItemInSubmenu(menu, "Playback", "10 Tracks Back") != nil, "ten songs back");
      Check(ItemInSubmenu(menu, "Playback", "10 Tracks Forward") != nil, "ten songs forward");
      Check(ItemInSubmenu(menu, "Playback", "Jump to Time…") != nil, "the song goes to the time of it");
      Check(ItemInSubmenu(menu, "Playback", "Jump to File…") != nil, "the song of the file goes on");

      /* the sound of the player */
      Check(ItemInSubmenu(menu, "Visualization", "Spectrum Analyser") != nil, "the bands of the sound");
      Check(ItemInSubmenu(menu, "Visualization", "Oscilloscope") != nil, "the shape of the sound");

      /* the list of the songs */
      Check(ItemInSubmenu(menu, "Playlist", "Open Playlist…") != nil, "the list of the songs is read");
      Check(ItemInSubmenu(menu, "Playlist", "Save Playlist…") != nil, "the list of the songs is written");

      /* the songs that are kept for later */
      Check(ItemInSubmenu(menu, "Bookmarks", "Edit Bookmarks…") != nil, "the bookmarks are changed");
      Check(ItemInSubmenu(menu, "Bookmarks", "Add Current as Bookmark") != nil,
            "the song that plays is kept for later");
    }

    /* the menu of the bar of the system */
    {
      NSMenu *menu = SkinCreateAppMenu(nullptr);
      Check(menu != nil, "the menu of the bar of the system is made");

      if (!menu)
        return 1;

      /* the menus of the bar are in the order they are read in */
      {
        const char *order[] = {"File", "View", "Playback", "Visualizations",
                               "Options", "Skins", "Bookmarks", "Help"};

        bool inOrder = [menu numberOfItems] == 8;

        for (int at = 0; inOrder && at < 8; at++)
        {
          NSMenuItem *item = [menu itemAtIndex:at];
          NSString *name = [NSString stringWithUTF8String:order[at]];

          inOrder = item && name && [[item title] isEqualToString:name];
        }

        Check(inOrder, "the menus of the bar are in the order they are read in");

        /* the menus stay in that order when they are put into the bar */
        NSMenu *made = SkinCreateAppMenu(nullptr);
        NSMenu *bar = [[NSMenu alloc] init];

        bool kept = false;

        if (made)
        {
          SkinInstallAppMenu(bar, made);
          kept = [bar numberOfItems] == 8 && [made numberOfItems] == 0;

          for (int at = 0; kept && at < 8; at++)
          {
            NSMenuItem *item = [bar itemAtIndex:at];
            NSString *name = [NSString stringWithUTF8String:order[at]];

            kept = item && name && [[item title] isEqualToString:name];
          }
        }

        Check(kept, "the menus stay in the order they were made in");
      }

      /* the files of the player */
      Check(ItemInSubmenu(menu, "File", "Open File...") != nil, "the files that are played");
      Check(ItemInSubmenu(menu, "File", "Add URL to Playlist...") != nil,
            "a place on the network is put in the list");
      Check(ItemInSubmenu(menu, "File", "Load Playlist...") != nil, "the list of the songs is read");
      Check(ItemInSubmenu(menu, "File", "Save Playlist As...") != nil, "the list of the songs is written");

      /* the windows of the player */
      Check(ItemInSubmenu(menu, "View", "Playlist Editor") != nil, "the window of the list of the songs");
      Check(ItemInSubmenu(menu, "View", "Equalizer") != nil, "the window of the equalizer");
      Check(ItemInSubmenu(menu, "View", "Video") != nil, "the window of the video");
      Check(ItemInSubmenu(menu, "View", "File Info") != nil, "the information of the song");

      /* the transport of the player */
      Check(ItemInSubmenu(menu, "Playback", "Previous") != nil, "the song before");
      Check(ItemInSubmenu(menu, "Playback", "Stop With Fadeout") != nil,
            "the sound goes down before the song stops");
      Check(ItemInSubmenu(menu, "Playback", "Jump to Time...") != nil, "the song goes to the time of it");
      Check(ItemInSubmenu(menu, "Playback", "Jump to File...") != nil, "the song of the file goes on");

      /* the sound of the player */
      Check(ItemInSubmenu(menu, "Visualizations", "Spectrum Analyser") != nil, "the bands of the sound");
      Check(ItemInSubmenu(menu, "Visualizations", "Oscilloscope") != nil, "the shape of the sound");

      /* the options of the player */
      Check(ItemInSubmenu(menu, "Options", "Preferences...") != nil, "the window of the settings");
      Check(ItemInSubmenu(menu, "Options", "Always on Top") != nil, "the window is always in front");
      Check(ItemInSubmenu(menu, "Options", "Double Size") != nil, "the window is twice the size");
      Check(ItemInSubmenu(menu, "Options", "EasyMove") != nil, "the window follows the mouse");
      Check(ItemInSubmenu(menu, "Options", "Repeat") != nil, "the list begins again when it is over");
      Check(ItemInSubmenu(menu, "Options", "Shuffle") != nil, "the songs play in a random order");

      /* the skins of the player */
      Check(ItemInSubmenu(menu, "Skins", "Skin Browser...") != nil, "the window of the skins");

      /* the songs that are kept for later */
      Check(ItemInSubmenu(menu, "Bookmarks", "Edit Bookmarks…") != nil, "the bookmarks are changed");
      Check(ItemInSubmenu(menu, "Bookmarks", "Add Current as Bookmark") != nil,
            "the song that plays is kept for later");

      /* what this player is */
      Check(ItemInSubmenu(menu, "Help", "About Winamp") != nil, "what this player is");
    }

    /* the place where the menus open */
    {
      /* the window of the player is as big as the skin of it */
      NSView *view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 275, 116)];

      /* the button of the menu of the title bar opens its menu there */
      CheckPlace(view, 6, 3, 1, 6, 113, "the menu of the player opens at the button of it");

      /* the button of the options of the player is at the left */
      CheckPlace(view, 11, 24, 1, 11, 92, "the menu of the options opens at the button of it");

      /* the bottom of the skin is the bottom of the window */
      CheckPlace(view, 100, 115, 1, 100, 1, "the menu of the bottom of the window opens there");

      /* the window that is twice the size has the skin twice as big */
      NSView *big = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 550, 232)];
      CheckPlace(big, 11, 24, 2, 22, 184, "the menu of the options opens at the button of it twice the size");
    }

    /* the menu of the name of the song */
    {
      NSMenu *menu = SkinCreateSongTitleMenu(nullptr);
      Check(menu != nil, "the menu of the name of the song is made");

      if (menu)
      {
        HasItem(menu, "View File Info…", "the information of the song is shown");
        HasItem(menu, "Jump to File…", "the song of the file goes on");
        HasItem(menu, "Jump to Time…", "the song goes to the time of it");
        HasItem(menu, "Autoscroll Songname", "the name of the song scrolls by itself");

        /* the rate that is given to the song */
        NSMenuItem *rating = ItemWithTitle(menu, "Rating");
        Check(rating != nil, "the rate of the song");
        if (rating)
        {
          HasItem(rating.submenu, "*****", "the rate of five stars");
          HasItem(rating.submenu, "No Rating", "the song has no rate");
        }
      }
    }

    /* the menu of the sound of the player */
    {
      NSMenu *menu = SkinCreateVisualisationMenu(nullptr);
      Check(menu != nil, "the menu of the sound of the player is made");

      if (menu)
      {
        HasItem(menu, "Spectrum Analyser", "the bands of the sound");
        HasItem(menu, "Oscilloscope", "the shape of the sound");
      }
    }

    /* the menus of the buttons of the list of the songs */
    {
      NSMenu *add = SkinCreatePlaylistAddMenu();
      Check(add != nil, "the menu of the button that adds songs is made");
      if (add)
      {
        HasItem(add, "Add File(s)", "the files are put in the list");
        HasItem(add, "Add Folder", "the folder is put in the list");
        HasItem(add, "Add URL", "the place on the network is put in the list");
      }

      NSMenu *remove = SkinCreatePlaylistRemoveMenu();
      Check(remove != nil, "the menu of the button that takes songs out is made");
      if (remove)
      {
        HasItem(remove, "Remove Selected", "the songs that are chosen are taken out");
        HasItem(remove, "Crop Selected", "the songs that are chosen are taken out of the list");
        HasItem(remove, "Clear Playlist", "the list of the songs is emptied");
        Check(ItemInSubmenu(remove, "Remove…", "Remove Missing Files from Playlist") != nil,
              "the songs that are not there are taken out");
        Check(ItemInSubmenu(remove, "Remove…", "Remove Duplicate Entries") != nil,
              "the songs that are in the list twice are taken out");
        Check(ItemInSubmenu(remove, "Remove…", "Physically Remove Selected File(s)") != nil,
              "the files of the songs are taken out of the disk");
      }

      NSMenu *select = SkinCreatePlaylistSelectMenu();
      Check(select != nil, "the menu of the button that chooses songs is made");
      if (select)
      {
        HasItem(select, "Select All", "all the songs are chosen");
        HasItem(select, "Select None", "none of the songs are chosen");
        HasItem(select, "Invert Selection", "the songs that are chosen are let go");
      }

      NSMenu *misc = SkinCreatePlaylistMiscMenu();
      Check(misc != nil, "the menu of the button that does the other things is made");
      if (misc)
      {
        Check(ItemInSubmenu(misc, "Sort", "Sort by Title") != nil, "the songs are put in order by the name of them");
        Check(ItemInSubmenu(misc, "Sort", "Sort by File Name") != nil, "the songs are put in order by the name of the file");
        Check(ItemInSubmenu(misc, "Sort", "Sort by Path and File Name") != nil, "the songs are put in order by the way to them");
        Check(ItemInSubmenu(misc, "Sort", "Reverse List") != nil, "the order of the songs is turned about");
        Check(ItemInSubmenu(misc, "Sort", "Randomize List") != nil, "the songs are put in a random order");
        Check(ItemInSubmenu(misc, "File Info", "File Info…") != nil, "the information of the songs");
        Check(ItemInSubmenu(misc, "File Info", "Playlist Entry…") != nil, "the name of a song is changed");
        Check(ItemInSubmenu(misc, "Misc", "Generate HTML Playlist") != nil, "the list of the songs is written as a page");
        Check(ItemInSubmenu(misc, "Misc", "Rebuild Titles on Selection") != nil, "the names of the songs are read out of their files again");
      }

      NSMenu *list = SkinCreatePlaylistListMenu();
      Check(list != nil, "the menu of the button of the list is made");
      if (list)
      {
        HasItem(list, "Open Playlist…", "the list of the songs is read");
        HasItem(list, "Save Playlist…", "the list of the songs is written");
        HasItem(list, "New Playlist (Clear)", "the list of the songs is emptied");
      }

      /* the menu of the list of the songs that opens with the right
         button of the mouse */
      NSMenu *songs = SkinCreatePlaylistMenu(nullptr);
      Check(songs != nil, "the menu of the list of the songs is made");
      if (songs)
      {
        HasItem(songs, "Show Playing Song", "the song that plays is shown in the list");
        HasItem(songs, "Move Up", "the songs that are chosen are moved up in the list");
        HasItem(songs, "Move Down", "the songs that are chosen are moved down in the list");
        HasItem(songs, "Font Bigger", "the names of the songs are made bigger");
        HasItem(songs, "Font Smaller", "the names of the songs are made smaller");
        HasItem(songs, "Font Reset", "the names of the songs go back to the size they had");

        /* the things of the menu have something to do */
        for (NSMenuItem *item in songs.itemArray)
        {
          if (item.isSeparatorItem)
            continue;

          Check(item.action != nil, "the thing of the menu of the list of the songs is done");
          break;
        }
      }
    }
  }

  printf("%s\n", g_failures ? "FAIL" : "OK");
  return g_failures ? 1 : 0;
}
