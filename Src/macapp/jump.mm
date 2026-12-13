/*
  The commands that jump to a time of a song and to a song of the list.

  These are the windows of the client of windows: the window of the time
  has the length of the song and the place the song is at in it, and the
  window of the list of the songs has the songs of the list in it.
*/

#include "jump.h"

#include <string>
#include <vector>

/*
  The headers of the api layer of the player come first, for the macros
  of the system do not get in the way of the ones of the layer.
*/
#include <bfc/platform/platform.h>
#include <bfc/wasabi_std.h>
#include <bfc/wasabi_std_wnd.h>

#import <AppKit/AppKit.h>

#include "../Winamp/playback/playback.h"
#include "../Winamp/playback/playlist.h"
#include "../Winamp/text.h"
#include "../Winamp/skin/skin_window.h"

/*
  The window of the time.  It has the length of the song that plays and the
  place the song is at in it.
*/
@interface WinampJumpToTimeWindow : NSWindow
{
  SkinWindow *player;
  NSTextField *lengthField;
  NSTextField *timeField;
}

- (id)initWithPlayer:(SkinWindow *)thePlayer;

@end

@implementation WinampJumpToTimeWindow

- (id)initWithPlayer:(SkinWindow *)thePlayer
{
  self = [super initWithContentRect:NSMakeRect(0, 0, 300, 150)
                            styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
                              backing:NSBackingStoreBuffered
                                defer:NO];

  if (!self)
    return nil;

  player = thePlayer;

  [self setTitle:@"Jump to Time"];
  [self center];

  NSView *content = [self contentView];

  NSTextField *label = [NSTextField labelWithString:@"Jump to Time"];
  [label setFrame:NSMakeRect(20, 100, 260, 20)];
  [label setFont:[NSFont boldSystemFontOfSize:13]];
  [content addSubview:label];

  NSTextField *lengthLabel = [NSTextField labelWithString:@"Track Length:"];
  [lengthLabel setFrame:NSMakeRect(20, 70, 110, 20)];
  [content addSubview:lengthLabel];

  lengthField = [NSTextField labelWithString:@""];
  [lengthField setFrame:NSMakeRect(140, 70, 130, 20)];
  [content addSubview:lengthField];

  NSTextField *timeLabel = [NSTextField labelWithString:@"Minutes:"];
  [timeLabel setFrame:NSMakeRect(20, 44, 110, 20)];
  [content addSubview:timeLabel];

  timeField = [[NSTextField alloc] initWithFrame:NSMakeRect(140, 44, 130, 20)];
  [content addSubview:timeField];

  NSButton *go = [[NSButton alloc] initWithFrame:NSMakeRect(200, 10, 70, 28)];
  [go setTitle:@"Go"];
  [go setBezelStyle:NSBezelStyleRounded];
  [go setKeyEquivalent:@"\r"];
  [go setTarget:self];
  [go setAction:@selector(go)];
  [content addSubview:go];

  NSButton *cancel = [[NSButton alloc] initWithFrame:NSMakeRect(120, 10, 70, 28)];
  [cancel setTitle:@"Cancel"];
  [cancel setBezelStyle:NSBezelStyleRounded];
  [cancel setKeyEquivalent:@"\033"];
  [cancel setTarget:self];
  [cancel setAction:@selector(cancel)];
  [content addSubview:cancel];

  [self readTimes];

  return self;
}

/*
  The length of the song and the place the song is at are put into the
  window.
*/
- (void)readTimes
{
  Playback *playback = player ? player->getPlayback() : nullptr;
  if (!playback)
    return;

  /* the length of the song */
  int length = playback->getLength();
  if (length < 0)
    length = 0;

  [lengthField setStringValue:[NSString stringWithFormat:@"%d:%02d", length / 60, length % 60]];

  /* the place the song is at */
  int at = playback->getPosition();
  if (at < 0)
    at = 0;

  [timeField setStringValue:[NSString stringWithFormat:@"%d:%02d", at / 60000, (at / 1000) % 60]];
}

/*
  The place of the song that is written in the window is taken.
*/
- (void)go
{
  NSString *text = [timeField stringValue];
  if (!text)
    return;

  /* the numbers of the text are looked for */
  int minutes = 0;
  int seconds = 0;
  bool found = false;

  const char *at = text.UTF8String;
  while (at && *at)
  {
    if (*at >= '0' && *at <= '9')
    {
      int number = 0;
      while (*at >= '0' && *at <= '9')
      {
        number = number * 10 + (*at - '0');
        at++;
      }

      found = true;

      /* the minutes come first when there is a colon after them */
      if (at && *at == ':')
      {
        at++;
        minutes = number;
        seconds = 0;
        continue;
      }

      seconds = number;
      continue;
    }

    at++;
  }

  if (!found)
    return;

  Playback *playback = player ? player->getPlayback() : nullptr;
  if (!playback)
    return;

  playback->seek(minutes * 60000 + seconds * 1000);

  [self close];
}

- (void)cancel
{
  [self close];
}

@end

/*
  The window of the list of the songs.  It has the songs of the list in it,
  and the song that is chosen plays.
*/
@interface WinampJumpToFileWindow : NSWindow <NSTableViewDataSource>
{
  SkinWindow *player;
  NSTableView *songList;
  NSSearchField *search;
  std::vector<std::wstring> songs;
}

- (id)initWithPlayer:(SkinWindow *)thePlayer;

@end

@implementation WinampJumpToFileWindow

- (id)initWithPlayer:(SkinWindow *)thePlayer
{
  self = [super initWithContentRect:NSMakeRect(0, 0, 460, 360)
                            styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                                       NSWindowStyleMaskResizable)
                              backing:NSBackingStoreBuffered
                                defer:NO];

  if (!self)
    return nil;

  player = thePlayer;

  [self setTitle:@"Jump to File"];
  [self center];

  NSView *content = [self contentView];

  search = [[NSSearchField alloc] initWithFrame:NSMakeRect(20, 320, 420, 24)];
  [search setTarget:self];
  [search setAction:@selector(searchChanged:)];
  [content addSubview:search];

  NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(20, 50, 420, 260)];
  [scroll setHasVerticalScroller:YES];
  [scroll setBorderType:NSBezelBorder];
  [scroll setAutoresizingMask:(NSViewWidthSizable | NSViewHeightSizable)];

  songList = [[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, 420, 260)];
  [songList setHeaderView:nil];
  [songList addTableColumn:[[NSTableColumn alloc] initWithIdentifier:@"name"]];
  [songList setDataSource:self];
  [songList setTarget:self];
  [songList setDoubleAction:@selector(playSong:)];
  [[[songList tableColumns] objectAtIndex:0] setWidth:410];
  [scroll setDocumentView:songList];
  [content addSubview:scroll];

  NSButton *go = [[NSButton alloc] initWithFrame:NSMakeRect(290, 12, 70, 28)];
  [go setTitle:@"Go"];
  [go setBezelStyle:NSBezelStyleRounded];
  [go setKeyEquivalent:@"\r"];
  [go setTarget:self];
  [go setAction:@selector(playSong:)];
  [content addSubview:go];

  NSButton *cancel = [[NSButton alloc] initWithFrame:NSMakeRect(210, 12, 70, 28)];
  [cancel setTitle:@"Cancel"];
  [cancel setBezelStyle:NSBezelStyleRounded];
  [cancel setKeyEquivalent:@"\033"];
  [cancel setTarget:self];
  [cancel setAction:@selector(cancel)];
  [content addSubview:cancel];

  [self readSongs];

  return self;
}

/*
  The songs of the list are put into the window.  When words are written in the search, only
  the songs that have them in their names are put in the list.
*/
- (void)readSongs
{
  songs.clear();

  Playback *playback = player ? player->getPlayback() : nullptr;
  Playlist *list = playback ? playback->getPlaylist() : nullptr;

  /* the words that are looked for */
  std::string wanted;
  NSString *searchText = [search stringValue];
  const char *bytes = [searchText UTF8String];
  if (bytes)
    wanted = bytes;

  if (list)
  {
    for (int i = 0; i < list->getCount(); i++)
    {
      std::wstring name = list->getTitle(i);
      if (name.empty())
      {
        const wchar_t *file = list->getFile(i);
        if (file)
          name = file;
      }

      /* the name of the song and the way to it are looked through */
      std::string bytes = Utf8FromWide(name);

      const wchar_t *file = list->getFile(i);
      std::string path = Utf8FromWide(file);

      /* the song is in the list when it has the words of the search in
         its name or in the way to it */
      if (!wanted.empty())
      {
        std::string lower = bytes;
        std::string lowerPath = path;

        for (size_t at = 0; at < lower.size(); at++)
        {
          if (lower[at] >= 'A' && lower[at] <= 'Z')
            lower[at] = (char)(lower[at] - 'A' + 'a');
        }
        for (size_t at = 0; at < lowerPath.size(); at++)
        {
          if (lowerPath[at] >= 'A' && lowerPath[at] <= 'Z')
            lowerPath[at] = (char)(lowerPath[at] - 'A' + 'a');
        }

        std::string lowerWanted = wanted;
        for (size_t at = 0; at < lowerWanted.size(); at++)
        {
          if (lowerWanted[at] >= 'A' && lowerWanted[at] <= 'Z')
            lowerWanted[at] = (char)(lowerWanted[at] - 'A' + 'a');
        }

        if (lower.find(lowerWanted) == std::string::npos &&
            lowerPath.find(lowerWanted) == std::string::npos)
          continue;
      }

      songs.push_back(name);
    }

    /* the song that plays is chosen in the list */
    int current = list->getCurrent();
    if (current >= 0 && current < (int)songs.size())
      [songList selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)current] byExtendingSelection:NO];
  }

  [songList reloadData];
}

/*
  The songs that have the words of the search in them are the only ones that
  are in the list.
*/
- (void)searchChanged:(id)sender
{
  [self readSongs];
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)table
{
  return (NSInteger)songs.size();
}

- (id)tableView:(NSTableView *)table objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row
{
  if (row < 0 || (size_t)row >= songs.size())
    return nil;

  std::wstring name = songs[(size_t)row];

  return [NSString stringWithUTF8String:Utf8FromWide(name).c_str()];
}

/*
  The song that is chosen plays.
*/
- (void)playSong:(id)sender
{
  NSInteger row = [songList clickedRow];
  if (row < 0)
    row = [songList selectedRow];

  if (row < 0)
    return;

  Playback *playback = player ? player->getPlayback() : nullptr;
  if (!playback)
    return;

  playback->playFile((int)row);

  [self close];
}

- (void)cancel
{
  [self close];
}

@end

/*
  The window of the time opens.
*/
void WinampShowJumpToTime(SkinWindow *window)
{
  @autoreleasepool
  {
    WinampJumpToTimeWindow *jump = [[WinampJumpToTimeWindow alloc] initWithPlayer:window];
    if (!jump)
      return;

    /*
      The player is brought to the front first, for a window of an
      application that is not in front does not get the keyboard.
    */
    Wasabi::Std::Wnd::activateApp();
    [jump makeKeyAndOrderFront:nil];
  }
}

/*
  The window of the list of the songs opens.
*/
void WinampShowJumpToFile(SkinWindow *window)
{
  @autoreleasepool
  {
    WinampJumpToFileWindow *jump = [[WinampJumpToFileWindow alloc] initWithPlayer:window];
    if (!jump)
      return;

    /*
      The player is brought to the front first, for a window of an
      application that is not in front does not get the keyboard.
    */
    Wasabi::Std::Wnd::activateApp();
    [jump makeKeyAndOrderFront:nil];
  }
}
