/*
  The window of the artwork.

  The picture of the album of the song is shown in this window, and it
  can be written into the file of the song, taken out of it, copied and
  saved as a file.
*/

#include "skin_artwork.h"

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

#include "../playback/tag.h"
#include "../apple_text.h"

/*
  The window of the artwork.  The picture of the album of the song is in
  it, and the buttons that write it into the file of the song, that take
  it out of it, that copy it and that save it as a file of its own.
*/
@interface WinampArtworkWindow : NSWindow
{
  /* the file of the song */
  std::wstring file;

  /* the picture of the album */
  NSImageView *picture;
  NSTextField *kind;
}

- (id)initWithFile:(const wchar_t *)theFile;

/* the picture of the album is read out of the file of the song again */
- (void)readPicture;

/* the picture of the album is written into the file of the song */
- (void)changePicture:(id)sender;

/* the picture of the album is taken out of the file of the song */
- (void)deletePicture:(id)sender;

/* the picture of the album is copied into the pasteboard of the system */
- (void)copyPicture:(id)sender;

/* the picture of the album is saved as a file of its own */
- (void)savePicture:(id)sender;

@end

/*
  The bytes of a picture are turned into the text of the foundation, the
  same way the name of a file of a picture is found.
*/
static NSString *KindOfPicture(NSString *path)
{
  NSString *suffix = [[path pathExtension] lowercaseString];

  if ([suffix isEqualToString:@"png"])
    return @"image/png";
  if ([suffix isEqualToString:@"jpg"] || [suffix isEqualToString:@"jpeg"])
    return @"image/jpeg";
  if ([suffix isEqualToString:@"gif"])
    return @"image/gif";
  if ([suffix isEqualToString:@"tif"] || [suffix isEqualToString:@"tiff"])
    return @"image/tiff";
  if ([suffix isEqualToString:@"bmp"])
    return @"image/bmp";

  return @"image/jpeg";
}

@implementation WinampArtworkWindow

- (id)initWithFile:(const wchar_t *)theFile
{
  self = [super initWithContentRect:NSMakeRect(0, 0, 360, 260)
                            styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
                              backing:NSBackingStoreBuffered
                                defer:NO];

  if (!self)
    return nil;

  if (theFile)
  {
    for (const wchar_t *at = theFile; *at; at++)
      file += (wchar_t)*at;
  }

  [self setTitle:@"Artwork"];
  [self center];

  NSView *content = [self contentView];

  /* the picture of the album of the song */
  picture = [[NSImageView alloc] initWithFrame:NSMakeRect(20, 40, 220, 200)];
  [picture setImageScaling:NSImageScaleProportionallyUpOrDown];
  [content addSubview:picture];

  /* the kind of the picture */
  kind = [NSTextField labelWithString:@""];
  [kind setFrame:NSMakeRect(20, 20, 220, 18)];
  [kind setFont:[NSFont systemFontOfSize:11]];
  [kind setTextColor:[NSColor grayColor]];
  [content addSubview:kind];

  /* the buttons of the page of the client of windows */
  NSButton *change = [[NSButton alloc] initWithFrame:NSMakeRect(250, 200, 100, 24)];
  [change setBezelStyle:NSBezelStyleRounded];
  [change setTitle:@"Change..."];
  [change setTarget:self];
  [change setAction:@selector(changePicture:)];
  [content addSubview:change];

  NSButton *save = [[NSButton alloc] initWithFrame:NSMakeRect(250, 170, 100, 24)];
  [save setBezelStyle:NSBezelStyleRounded];
  [save setTitle:@"Save As..."];
  [save setTarget:self];
  [save setAction:@selector(savePicture:)];
  [content addSubview:save];

  NSButton *copy = [[NSButton alloc] initWithFrame:NSMakeRect(250, 140, 100, 24)];
  [copy setBezelStyle:NSBezelStyleRounded];
  [copy setTitle:@"Copy"];
  [copy setTarget:self];
  [copy setAction:@selector(copyPicture:)];
  [content addSubview:copy];

  NSButton *paste = [[NSButton alloc] initWithFrame:NSMakeRect(250, 110, 100, 24)];
  [paste setBezelStyle:NSBezelStyleRounded];
  [paste setTitle:@"Paste"];
  [paste setTarget:self];
  [paste setAction:@selector(changePicture:)];
  [content addSubview:paste];

  NSButton *remove = [[NSButton alloc] initWithFrame:NSMakeRect(250, 80, 100, 24)];
  [remove setBezelStyle:NSBezelStyleRounded];
  [remove setTitle:@"Delete"];
  [remove setTarget:self];
  [remove setAction:@selector(deletePicture:)];
  [content addSubview:remove];

  [self readPicture];

  return self;
}

/*
  The picture of the album of the song is read out of the file of it, the
  same way the client of windows reads it out of the file of the song.
*/
- (void)readPicture
{
  std::string data;
  std::string mime;

  [picture setImage:nil];
  [kind setStringValue:@""];

  if (file.empty() || !TagReadPicture(file.c_str(), &data, &mime) || data.empty())
    return;

  NSData *bytes = [NSData dataWithBytes:data.data() length:data.size()];
  NSImage *art = bytes ? [[NSImage alloc] initWithData:bytes] : nil;

  if (!art)
    return;

  [picture setImage:art];
  [kind setStringValue:NSStringFromUtf8(mime)];
}

/*
  The picture of the album of the song is written into the file of it, the
  same way the client of windows writes it into the file of the song.
*/
- (void)changePicture:(id)sender
{
  if (file.empty())
    return;

  NSOpenPanel *panel = [NSOpenPanel openPanel];
  [panel setAllowsMultipleSelection:NO];
  [panel setCanChooseFiles:YES];
  [panel setMessage:@"Choose the picture of the album of the song."];

  if ([panel runModal] != NSModalResponseOK)
    return;

  NSURL *url = [panel URL];
  if (!url)
    return;

  NSData *bytes = [NSData dataWithContentsOfURL:url];
  if (!bytes || !bytes.length)
    return;

  NSString *mime = KindOfPicture([url path]);

  if (!TagWritePicture(file.c_str(), (const char *)[bytes bytes], [bytes length],
                       [mime UTF8String]))
    return;

  [self readPicture];
}

/*
  The picture of the album of the song is taken out of the file of it, the
  same way the client of windows takes it out of the file of the song.
*/
- (void)deletePicture:(id)sender
{
  if (file.empty())
    return;

  if (!TagWritePicture(file.c_str(), nullptr, 0, nullptr))
    return;

  [self readPicture];
}

/*
  The picture of the album of the song is copied into the pasteboard of
  the system.
*/
- (void)copyPicture:(id)sender
{
  if (file.empty())
    return;

  std::string data;
  std::string mime;

  if (!TagReadPicture(file.c_str(), &data, &mime) || data.empty())
    return;

  NSPasteboard *board = [NSPasteboard generalPasteboard];
  [board clearContents];

  NSData *bytes = [NSData dataWithBytes:data.data() length:data.size()];
  NSString *type = [NSString stringWithUTF8String:mime.c_str()];

  if (bytes && type)
    [board setData:bytes forType:type];
}

/*
  The picture of the album of the song is saved as a file of its own, the
  same way the client of windows saves it.
*/
- (void)savePicture:(id)sender
{
  if (file.empty())
    return;

  std::string data;
  std::string mime;

  if (!TagReadPicture(file.c_str(), &data, &mime) || data.empty())
    return;

  NSSavePanel *panel = [NSSavePanel savePanel];
  [panel setMessage:@"Save the picture of the album of the song."];

  NSString *name = @"cover.jpg";
  if (mime == "image/png")
    name = @"cover.png";
  else if (mime == "image/gif")
    name = @"cover.gif";

  [panel setNameFieldStringValue:name];

  if ([panel runModal] != NSModalResponseOK)
    return;

  NSURL *url = [panel URL];
  if (!url)
    return;

  NSData *bytes = [NSData dataWithBytes:data.data() length:data.size()];
  if (!bytes)
    return;

  [bytes writeToURL:url atomically:YES];
}

@end

/*
  The window of the artwork opens, with the picture of the album of the
  song of the file that is named.
*/
NSWindow *WinampShowArtwork(const wchar_t *file)
{
  @autoreleasepool
  {
    if (!file || !file[0])
      return nil;

    WinampArtworkWindow *editor = [[WinampArtworkWindow alloc] initWithFile:file];
    if (!editor)
      return nil;

    /*
      The player is brought to the front first, for a window of an
      application that is not in front does not get the keyboard.
    */
    Wasabi::Std::Wnd::activateApp();
    [editor makeKeyAndOrderFront:nil];

    return editor;
  }
}
