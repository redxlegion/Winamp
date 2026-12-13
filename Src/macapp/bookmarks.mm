/*
  The bookmarks of the player.

  The bookmarks are the songs that are kept for later.  The window of
  them has the bookmarks in it, and they can be taken out of it.
*/

#include "bookmarks.h"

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

#include "../Winamp/playback/bookmarks.h"
#include "../Winamp/text.h"
#include "../Winamp/skin/skin_window.h"

/*
  The window of the bookmarks.  It has the bookmarks in it, and the songs
  that they point at can be taken out of the list of the songs.
*/
@interface WinampBookmarksWindow : NSWindow <NSTableViewDataSource>
{
  SkinWindow *player;
  Bookmarks *bookmarks;

  NSTableView *list;
  std::vector<Bookmark> entries;
}

- (id)initWithPlayer:(SkinWindow *)thePlayer bookmarks:(Bookmarks *)theBookmarks;

/* the song that plays is put in the list of the bookmarks */
- (void)addBookmark:(id)sender;

/* the name and the way of the bookmark that is chosen are changed */
- (void)editBookmark:(id)sender;

@end

/*
  The window that changes a bookmark.  It has the name of the song and the
  way to it in it.
*/
@interface WinampBookmarkEditWindow : NSWindow
{
  NSTextField *titleField;
  NSTextField *fileField;

  /* the name and the way of the song, in the wide letters */
  std::wstring titleText;
  std::wstring fileText;
}

- (id)initWithTitle:(const wchar_t *)title file:(const wchar_t *)file;
- (const wchar_t *)title;
- (const wchar_t *)file;

/* the way to the song is looked for */
- (void)browseForFile:(id)sender;

@end

@implementation WinampBookmarksWindow

- (id)initWithPlayer:(SkinWindow *)thePlayer bookmarks:(Bookmarks *)theBookmarks
{
  self = [super initWithContentRect:NSMakeRect(0, 0, 460, 320)
                            styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                                       NSWindowStyleMaskResizable)
                              backing:NSBackingStoreBuffered
                                defer:NO];

  if (!self)
    return nil;

  player = thePlayer;
  self->bookmarks = theBookmarks;

  [self setTitle:@"Bookmarks"];
  [self center];

  NSView *content = [self contentView];

  NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(20, 50, 420, 230)];
  [scroll setHasVerticalScroller:YES];
  [scroll setBorderType:NSBezelBorder];
  [scroll setAutoresizingMask:(NSViewWidthSizable | NSViewHeightSizable)];

  list = [[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, 420, 230)];
  [list setHeaderView:nil];
  [list addTableColumn:[[NSTableColumn alloc] initWithIdentifier:@"name"]];
  [list addTableColumn:[[NSTableColumn alloc] initWithIdentifier:@"file"]];
  [list setDataSource:self];
  [list setTarget:self];
  [list setDoubleAction:@selector(playBookmark:)];
  [[[list tableColumns] objectAtIndex:0] setWidth:220];
  [[[list tableColumns] objectAtIndex:1] setWidth:200];
  [scroll setDocumentView:list];
  [content addSubview:scroll];

  NSButton *play = [[NSButton alloc] initWithFrame:NSMakeRect(290, 12, 70, 28)];
  [play setTitle:@"Play"];
  [play setBezelStyle:NSBezelStyleRounded];
  [play setTarget:self];
  [play setAction:@selector(playBookmark:)];
  [content addSubview:play];

  NSButton *remove = [[NSButton alloc] initWithFrame:NSMakeRect(210, 12, 70, 28)];
  [remove setTitle:@"Delete"];
  [remove setBezelStyle:NSBezelStyleRounded];
  [remove setTarget:self];
  [remove setAction:@selector(removeBookmark:)];
  [content addSubview:remove];

  NSButton *edit = [[NSButton alloc] initWithFrame:NSMakeRect(130, 12, 70, 28)];
  [edit setTitle:@"Edit"];
  [edit setBezelStyle:NSBezelStyleRounded];
  [edit setTarget:self];
  [edit setAction:@selector(editBookmark:)];
  [content addSubview:edit];

  NSButton *add = [[NSButton alloc] initWithFrame:NSMakeRect(50, 12, 70, 28)];
  [add setTitle:@"Add"];
  [add setBezelStyle:NSBezelStyleRounded];
  [add setTarget:self];
  [add setAction:@selector(addBookmark:)];
  [content addSubview:add];

  NSButton *close = [[NSButton alloc] initWithFrame:NSMakeRect(370, 12, 70, 28)];
  [close setTitle:@"Close"];
  [close setBezelStyle:NSBezelStyleRounded];
  [close setKeyEquivalent:@"\033"];
  [close setTarget:self];
  [close setAction:@selector(closeWindow)];
  [content addSubview:close];

  [self readBookmarks];

  return self;
}

/*
  The bookmarks that are in the file are put into the window.
*/
- (void)readBookmarks
{
  entries.clear();

  if (bookmarks)
    entries = bookmarks->list();

  [list reloadData];
}

/*
  The list of the bookmarks.
*/
- (NSInteger)numberOfRowsInTableView:(NSTableView *)table
{
  return (NSInteger)entries.size();
}

- (id)tableView:(NSTableView *)table objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row
{
  if (row < 0 || (size_t)row >= entries.size())
    return nil;

  /* the name of the song is in the first column and the way to it is in the second */
  const std::wstring &text = [[column identifier] isEqualToString:@"file"]
                                  ? entries[(size_t)row].file
                                  : entries[(size_t)row].title;

  return [NSString stringWithUTF8String:Utf8FromWide(text).c_str()];
}

/*
  The song of the bookmark that is chosen plays.
*/
- (void)playBookmark:(id)sender
{
  NSInteger row = [list clickedRow];
  if (row < 0)
    row = [list selectedRow];

  if (row < 0 || (size_t)row >= entries.size())
    return;

  const Bookmark &entry = entries[(size_t)row];

  if (player && player->getPlayback())
  {
    /* the song is put in the list of the songs and it plays */
    Playlist *songs = player->getPlayback()->getPlaylist();
    songs->clear();
    songs->addFile(entry.file.c_str());
    songs->setInfo(0, entry.title.c_str(), -1);

    player->getPlayback()->playFile(0);
  }
}

/*
  The song that plays is put in the list of the bookmarks.
*/
- (void)addBookmark:(id)sender
{
  if (!bookmarks || !player || !player->getPlayback())
    return;

  Playlist *songs = player->getPlayback()->getPlaylist();
  int current = songs->getCurrent();
  if (current < 0)
    return;

  const wchar_t *file = songs->getFile(current);
  if (!file || !file[0])
    return;

  bookmarks->add(file, songs->getTitle(current));

  [self readBookmarks];
}

/*
  The name and the way of the bookmark that is chosen are changed.
*/
- (void)editBookmark:(id)sender
{
  NSInteger row = [list selectedRow];
  if (row < 0)
    row = [list clickedRow];

  if (row < 0 || (size_t)row >= entries.size() || !bookmarks)
    return;

  const Bookmark &entry = entries[(size_t)row];

  WinampBookmarkEditWindow *editor =
      [[WinampBookmarkEditWindow alloc] initWithTitle:entry.title.c_str() file:entry.file.c_str()];
  if (!editor)
    return;

  [NSApp runModalForWindow:editor];

  const wchar_t *title = [editor title];
  const wchar_t *file = [editor file];
  if (title && title[0] && file && file[0])
  {
    bookmarks->set((int)row, file, title);
    [self readBookmarks];
  }

  [editor close];
}

/*
  The bookmark that is chosen is taken out of the file.
*/
- (void)removeBookmark:(id)sender
{
  NSInteger row = [list selectedRow];
  if (row < 0)
    row = [list clickedRow];

  if (row < 0 || !bookmarks)
    return;

  bookmarks->remove((int)row);

  [self readBookmarks];
}

- (void)closeWindow
{
  [self close];
}

@end

@implementation WinampBookmarkEditWindow

- (id)initWithTitle:(const wchar_t *)title file:(const wchar_t *)file
{
  self = [super initWithContentRect:NSMakeRect(0, 0, 460, 170)
                            styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
                              backing:NSBackingStoreBuffered
                                defer:NO];

  if (!self)
    return nil;

  [self setTitle:@"Edit Bookmark"];

  NSView *content = [self contentView];

  /* the name of the song */
  NSTextField *titleLabel = [NSTextField labelWithString:@"Title:"];
  [titleLabel setFrame:NSMakeRect(20, 125, 60, 20)];
  [content addSubview:titleLabel];

  titleField = [[NSTextField alloc] initWithFrame:NSMakeRect(85, 122, 350, 24)];
  [titleField setEditable:YES];
  if (title)
  {
    NSString *text = [NSString stringWithUTF8String:Utf8FromWide(title).c_str()];
    if (text)
      [titleField setStringValue:text];
  }
  [content addSubview:titleField];

  /* the way to the song */
  NSTextField *fileLabel = [NSTextField labelWithString:@"File:"];
  [fileLabel setFrame:NSMakeRect(20, 90, 60, 20)];
  [content addSubview:fileLabel];

  fileField = [[NSTextField alloc] initWithFrame:NSMakeRect(85, 87, 275, 24)];
  [fileField setEditable:YES];
  if (file)
  {
    NSString *text = [NSString stringWithUTF8String:Utf8FromWide(file).c_str()];
    if (text)
      [fileField setStringValue:text];
  }
  [content addSubview:fileField];

  NSButton *browse = [[NSButton alloc] initWithFrame:NSMakeRect(365, 85, 70, 26)];
  [browse setTitle:@"Browse..."];
  [browse setBezelStyle:NSBezelStyleRounded];
  [browse setTarget:self];
  [browse setAction:@selector(browseForFile:)];
  [content addSubview:browse];

  /* the buttons */
  NSButton *ok = [[NSButton alloc] initWithFrame:NSMakeRect(280, 20, 70, 28)];
  [ok setTitle:@"OK"];
  [ok setBezelStyle:NSBezelStyleRounded];
  [ok setKeyEquivalent:@"\r"];
  [ok setTarget:self];
  [ok setAction:@selector(okPressed:)];
  [content addSubview:ok];

  NSButton *cancel = [[NSButton alloc] initWithFrame:NSMakeRect(200, 20, 70, 28)];
  [cancel setTitle:@"Cancel"];
  [cancel setBezelStyle:NSBezelStyleRounded];
  [cancel setKeyEquivalent:@"\033"];
  [cancel setTarget:self];
  [cancel setAction:@selector(cancelPressed:)];
  [content addSubview:cancel];

  return self;
}

/*
  The way to the song is looked for.
*/
- (void)browseForFile:(id)sender
{
  NSOpenPanel *panel = [NSOpenPanel openPanel];
  [panel setCanChooseFiles:YES];
  [panel setCanChooseDirectories:NO];
  [panel setAllowsMultipleSelection:NO];

  if ([panel runModal] == NSModalResponseOK)
  {
    NSURL *url = [panel URL];
    NSString *path = [url path];
    if (path)
      [fileField setStringValue:path];
  }
}

- (void)okPressed:(id)sender
{
  [NSApp stopModalWithCode:NSModalResponseOK];
}

- (void)cancelPressed:(id)sender
{
  [NSApp stopModalWithCode:NSModalResponseCancel];
}

/* the name of the song */
- (const wchar_t *)title
{
  titleText = WideFromUtf8([[titleField stringValue] UTF8String]);

  return titleText.c_str();
}

/* the way to the song */
- (const wchar_t *)file
{
  fileText = WideFromUtf8([[fileField stringValue] UTF8String]);

  return fileText.c_str();
}

@end

/*
  The window of the bookmarks opens.
*/
NSWindow *WinampShowBookmarks(SkinWindow *window, Bookmarks *bookmarks)
{
  @autoreleasepool
  {
    WinampBookmarksWindow *editor = [[WinampBookmarksWindow alloc] initWithPlayer:window
                                                                          bookmarks:bookmarks];
    if (!editor)
      return nullptr;

    /*
      The player is brought to the front first, for a window of an
      application that is not in front does not get the keyboard.
    */
    Wasabi::Std::Wnd::activateApp();
    [editor makeKeyAndOrderFront:nil];

    return editor;
  }
}
