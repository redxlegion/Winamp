/*
  The window that says what this player is.

  It has the pages of the window of the client of windows: the
  information of the player, the people that made it, the keys of the
  keyboard of it and the versions of it.
*/

#include "about.h"

#include <string>

/*
  The headers of the foundation of the player are read before the ones of
  the system of macOS, for the system has macros of its own with the names
  of the templates of the foundation.
*/
#include <bfc/platform/platform.h>
#include <bfc/wasabi_std.h>

#import <AppKit/AppKit.h>

#include "../Winamp/config/config.h"
#include "../Winamp/config/settings.h"
#include "../Winamp/playback/playback.h"
#include "../Winamp/text.h"
#include "../Winamp/skin/skin_window.h"

/* the version of the player */
static NSString *const kVersion = @"5.9.2";

/*
  The window of the information of the player.  It holds the pages of it.
*/
@interface WinampAboutWindow : NSWindow
{
  SkinWindow *skinPlayer;
  Config *skinConfig;

  /* the pages of the window, and the buttons that show them */
  NSMutableArray *pages;
  NSMutableArray *tabs;

  /* the place of the page of the window */
  NSView *content;
}
- (id)initWithPlayer:(SkinWindow *)thePlayer config:(Config *)theConfig;
- (void)fillPages;

/* the buttons of the pages, for the function that shows the window */
- (NSArray *)tabs;

/* a page is shown */
- (void)selectTab:(id)sender;
@end

@implementation WinampAboutWindow

/*
  A page of the window is made.  The text of it is written in it.
*/
- (NSView *)addPage:(NSString *)name text:(NSString *)text
{
  NSTextView *view = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 460, 350)];
  [view setEditable:NO];
  [view setRichText:NO];
  [view setVerticallyResizable:YES];
  [view setHorizontallyResizable:NO];
  [view setAutoresizingMask:(NSViewWidthSizable | NSViewHeightSizable)];
  [view setFont:[NSFont systemFontOfSize:12]];

  /* the colour of the text is the one of the system, so that the page is
     readable in both the light and the dark modes */
  NSMutableAttributedString *styled =
      [[NSMutableAttributedString alloc] initWithString:text];
  [styled addAttribute:NSForegroundColorAttributeName
                 value:[NSColor labelColor]
                 range:NSMakeRange(0, [styled length])];

  [[view textStorage] setAttributedString:styled];

  NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 460, 350)];
  [scroll setDocumentView:view];
  [scroll setHasVerticalScroller:YES];
  [scroll setBorderType:NSBezelBorder];
  [scroll setAutoresizingMask:(NSViewWidthSizable | NSViewHeightSizable)];

  [pages addObject:scroll];

  /* the button of the page is in the row of the buttons */
  NSButton *tab = [[NSButton alloc] initWithFrame:NSMakeRect(0, 0, 100, 22)];
  [tab setTitle:name];
  [tab setBezelStyle:NSBezelStyleRegularSquare];
  [tab setTarget:self];
  [tab setAction:@selector(selectTab:)];
  [tab setTag:(int)pages.count - 1];

  [tabs addObject:tab];

  return scroll;
}

/*
  The window is made.  The pages of it are put in it when it is shown,
  for the information of the player changes while it plays.
*/
- (id)initWithPlayer:(SkinWindow *)thePlayer config:(Config *)theConfig
{
  self = [super initWithContentRect:NSMakeRect(0, 0, 480, 400)
                            styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                                       NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable)
                              backing:NSBackingStoreBuffered
                                defer:NO];

  if (!self)
    return nil;

  skinPlayer = thePlayer;
  skinConfig = theConfig;

  [self setTitle:@"About Winamp"];

  pages = [[NSMutableArray alloc] init];
  tabs = [[NSMutableArray alloc] init];

  /* the place of the page of the window is in the window */
  content = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 480, 400)];
  [[self contentView] addSubview:content];

  /* the pages of the window are put in it */
  [self fillPages];

  /* the first page is shown */
  [self selectTab:[tabs objectAtIndex:0]];

  [self center];

  return self;
}

/*
  The page that is chosen is shown.
*/
- (void)selectTab:(id)sender
{
  int index = [sender tag];
  if (index < 0 || (size_t)index >= pages.count)
    return;

  for (NSView *page in pages)
    [page removeFromSuperview];

  NSView *page = [pages objectAtIndex:(NSUInteger)index];
  [page setFrame:NSMakeRect(10, 10, 460, 350)];
  [content addSubview:page];

  for (NSButton *tab in tabs)
    [tab setBezelStyle:NSBezelStyleRegularSquare];

  [sender setBezelStyle:NSBezelStyleTexturedRounded];
}

/*
  The pages of the window are filled with the information of the player.
*/
- (void)fillPages
{
  /* the pages of the last time are taken away */
  for (NSView *page in pages)
    [page removeFromSuperview];

  for (NSButton *tab in tabs)
    [tab removeFromSuperview];

  [pages removeAllObjects];
  [tabs removeAllObjects];

  /* the information of the player */
  {
    NSMutableString *text = [NSMutableString string];

    [text appendFormat:@"Winamp %@\n", kVersion];
    [text appendString:@"\n"];
    [text appendString:@"The port of the desktop client of Winamp to macOS.\n"];
    [text appendString:@"\n"];

    /* the system that the player is on */
    NSOperatingSystemVersion version = [[NSProcessInfo processInfo] operatingSystemVersion];
    [text appendFormat:@"The system: macOS %ld.%ld.%ld\n",
                          (long)version.majorVersion, (long)version.minorVersion,
                          (long)version.patchVersion];

    /* the number of the processors of the mac */
    [text appendFormat:@"The processors of the mac: %ld\n",
                          (long)[[NSProcessInfo processInfo] activeProcessorCount]];

    /* the skin of the player */
    if (skinPlayer)
    {
      const wchar_t *skin = skinPlayer->getSkinDirectory();
      if (skin && skin[0])
      {
        std::string narrow = Utf8FromWide(skin);

        [text appendFormat:@"The skin: %s\n", narrow.c_str()];
      }
    }

    /* the plugins of the player */
    if (skinPlayer && skinPlayer->getPlayback())
    {
      Playback *playback = skinPlayer->getPlayback();

      /* the plugin that is actually loaded is the one that is shown; when
         the plugins are not loaded yet, the one that is chosen in the
         settings is shown instead */
      const wchar_t *input = playback->getLoadedInputPlugin();
      if (!input || !input[0])
        input = playback->getInputPlugin();

      const wchar_t *output = playback->getLoadedOutputPlugin();
      if (!output || !output[0])
        output = playback->getOutputPlugin();

      std::string inputNarrow = Utf8FromWide(input);
      std::string outputNarrow = Utf8FromWide(output);

      if (!inputNarrow.empty())
        [text appendFormat:@"The plugin that reads the songs: %s\n", inputNarrow.c_str()];
      if (!outputNarrow.empty())
        [text appendFormat:@"The plugin that writes the sound: %s\n", outputNarrow.c_str()];
    }

    [self addPage:@"Winamp" text:text];
  }

  /* the people that made the player */
  {
    NSMutableString *text = [NSMutableString string];

    [text appendString:@"Winamp™\n"];
    [text appendString:@"Copyright © 1997-2024 Nullsoft, Inc.\n"];
    [text appendString:@"\n"];
    [text appendString:@"This is the port of the desktop client of Winamp to macOS.  It is made with the source of the client of Winamp 5.x, which Nullsoft released to the community, and it is made under the same terms of the licence.\n"];
    [text appendString:@"\n"];
    [text appendString:@"The port is made with the window layer of the api layer of the player, the drawing is made with CoreGraphics, and the sound is played with the plugins of the player, the same way the client of windows does it.\n"];
    [text appendString:@"\n"];
    [text appendString:@"Thanks to everybody who wrote the client of windows, for the player would not be here without it.\n"];

    [self addPage:@"Credits" text:text];
  }

  /* the keys of the keyboard of the player */
  {
    NSMutableString *text = [NSMutableString string];

    [text appendString:@"The keys of the keyboard of the player\n"];
    [text appendString:@"\n"];
    [text appendString:@"Z\tthe song before\n"];
    [text appendString:@"X\tthe song plays\n"];
    [text appendString:@"C\tthe song pauses\n"];
    [text appendString:@"V\tthe song stops\n"];
    [text appendString:@"B\tthe song after\n"];
    [text appendString:@"L\tthe files are put in the list\n"];
    [text appendString:@"R\tthe list begins again when it is over\n"];
    [text appendString:@"S\tthe songs play in a random order\n"];
    [text appendString:@"J\tthe song of the file goes on\n"];
    [text appendString:@"\n"];
    [text appendString:@"With the control key held down\n"];
    [text appendString:@"\n"];
    [text appendString:@"Ctrl+T\tthe time that is gone or the time that is left\n"];
    [text appendString:@"Ctrl+A\tthe window is always in front\n"];
    [text appendString:@"Ctrl+D\tthe window is twice the size\n"];
    [text appendString:@"Ctrl+E\tthe window follows the mouse\n"];
    [text appendString:@"Ctrl+Z\tthe first song of the list\n"];
    [text appendString:@"Ctrl+B\tthe last song of the list\n"];
    [text appendString:@"Ctrl+V\tthe player stops after the song\n"];
    [text appendString:@"Ctrl+L\ta place on the network is opened\n"];
    [text appendString:@"Ctrl+P\tthe window of the settings\n"];
    [text appendString:@"\n"];
    [text appendString:@"With the alt key held down\n"];
    [text appendString:@"\n"];
    [text appendString:@"Alt+E\tthe window of the list of the songs\n"];
    [text appendString:@"Alt+G\tthe window of the equalizer\n"];
    [text appendString:@"Alt+V\tthe window of the video\n"];
    [text appendString:@"Alt+S\tthe window of the skins\n"];
    [text appendString:@"Alt+3\tthe information of the song\n"];
    [text appendString:@"\n"];
    [text appendString:@"The keys that have no letter of them\n"];
    [text appendString:@"\n"];
    [text appendString:@"Insert\ta folder of songs is put in the list\n"];
    [text appendString:@"F3\tthe list of the songs is looked through\n"];
    [text appendString:@"F5\tthe skin of the player is read again\n"];
    [text appendString:@"\n"];
    [text appendString:@"In the window of the list of the songs\n"];
    [text appendString:@"\n"];
    [text appendString:@"Space\tthe song that plays is shown\n"];
    [text appendString:@"Return\tthe song that is chosen plays\n"];
    [text appendString:@"Delete\tthe songs that are chosen are taken out of the list\n"];
    [text appendString:@"Ctrl+A\tall the songs are chosen\n"];
    [text appendString:@"Ctrl+I\tthe songs that are chosen are let go\n"];
    [text appendString:@"Ctrl+N\tthe list is emptied\n"];
    [text appendString:@"Ctrl+O\tthe list is read\n"];
    [text appendString:@"Ctrl+S\tthe list is written\n"];

    [self addPage:@"Keyboard shortcuts" text:text];
  }

  /* the versions of the player */
  {
    NSMutableString *text = [NSMutableString string];

    [text appendString:@"The versions of the player\n"];
    [text appendString:@"\n"];
    [text appendString:@"5.9.2\tthis one, the port of the client to macOS\n"];
    [text appendString:@"5.9\tthe client of windows\n"];
    [text appendString:@"5.8\tthe client of windows\n"];
    [text appendString:@"5.7\tthe client of windows\n"];
    [text appendString:@"5.6\tthe client of windows\n"];
    [text appendString:@"5.5\tthe client of windows\n"];

    [self addPage:@"Version history" text:text];
  }

  /* the buttons of the pages are put in the window in a row */
  CGFloat x = 10;
  for (NSButton *tab in tabs)
  {
    [tab setFrame:NSMakeRect(x, 368, 100, 22)];
    [content addSubview:tab];
    x += 105;
  }
}

/* the buttons of the pages */
- (NSArray *)tabs
{
  return tabs;
}

@end

/*
  The window that says what this player is.  It is made once and shown again
  when it is asked for.
*/
NSWindow *WinampShowAbout(SkinWindow *window, Config *config)
{
  static WinampAboutWindow *about = nil;

  if (!about)
    about = [[WinampAboutWindow alloc] initWithPlayer:window config:config];
  else
  {
    /* the pages of the window are filled again, for the information of
       the player changes while it plays */
    [about fillPages];

    [about selectTab:[[about tabs] objectAtIndex:0]];
  }

  [about orderFront:nil];

  return about;
}
