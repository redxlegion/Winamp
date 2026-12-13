/*
  The looking through of the list of the songs.

  The client of windows has a window in which the text of a song is
  written, and the list of the songs is put to the song that has the
  text in it.
*/

#include "search.h"

#include <string>

/*
  The headers of the api layer of the player come first, for the macros
  of the system do not get in the way of the ones of the layer.
*/
#include <bfc/platform/platform.h>
#include <bfc/wasabi_std.h>
#include <bfc/wasabi_std_wnd.h>

#import <AppKit/AppKit.h>

#include "../Winamp/skin/skin_window.h"
#include "../Winamp/text.h"

/*
  The window of the looking through of the list of the songs.
*/
@interface WinampSearchWindow : NSWindow
{
  SkinWindow *player;

  NSTextField *field;
  NSTextField *message;
}

- (id)initWithPlayer:(SkinWindow *)thePlayer;

@end

@implementation WinampSearchWindow

- (id)initWithPlayer:(SkinWindow *)thePlayer
{
  self = [super initWithContentRect:NSMakeRect(0, 0, 380, 130)
                            styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
                              backing:NSBackingStoreBuffered
                                defer:NO];

  if (!self)
    return nil;

  player = thePlayer;

  [self setTitle:@"Find"];
  [self center];

  NSView *content = [self contentView];

  NSTextField *label = [NSTextField labelWithString:@"Find:"];
  [label setFrame:NSMakeRect(20, 80, 60, 20)];
  [content addSubview:label];

  field = [[NSTextField alloc] initWithFrame:NSMakeRect(80, 78, 270, 22)];
  [content addSubview:field];

  message = [NSTextField labelWithString:@""];
  [message setFrame:NSMakeRect(20, 50, 340, 18)];
  [content addSubview:message];

  NSButton *find = [[NSButton alloc] initWithFrame:NSMakeRect(280, 15, 70, 28)];
  [find setTitle:@"Find"];
  [find setBezelStyle:NSBezelStyleRounded];
  [find setKeyEquivalent:@"\r"];
  [find setTarget:self];
  [find setAction:@selector(findSong)];
  [content addSubview:find];

  NSButton *close = [[NSButton alloc] initWithFrame:NSMakeRect(200, 15, 70, 28)];
  [close setTitle:@"Close"];
  [close setBezelStyle:NSBezelStyleRounded];
  [close setKeyEquivalent:@"\033"];
  [close setTarget:self];
  [close setAction:@selector(closeWindow)];
  [content addSubview:close];

  [self setInitialFirstResponder:field];

  return self;
}

/*
  The song that has the text of it in it is looked for in the list of the
  songs, and the list is put to it.
*/
- (void)findSong
{
  if (!player)
    return;

  NSString *text = [field stringValue];
  if (!text || !text.length)
    return;

  std::wstring wide = WideFromUtf8(text.UTF8String);

  int index = player->getPlaylistWindow()->findSong(wide.c_str());

  if (index < 0)
  {
    [message setStringValue:@"There is no song with that name in the list."];
    return;
  }

  [message setStringValue:@""];
  player->getPlaylistWindow()->showSong(index);
}

/*
  The window goes away.
*/
- (void)closeWindow
{
  [self close];
}

@end

/*
  The window of the looking through of the list of the songs opens.
*/
void WinampShowSearch(SkinWindow *window)
{
  @autoreleasepool
  {
    WinampSearchWindow *search = [[WinampSearchWindow alloc] initWithPlayer:window];
    if (!search)
      return;

    /*
      The player is brought to the front first, for a window of an
      application that is not in front does not get the keyboard.
    */
    Wasabi::Std::Wnd::activateApp();
    [search makeKeyAndOrderFront:nil];
  }
}
