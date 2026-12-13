/*
  The names of the songs.

  The names of a song are in the tags of the file of it.  This window
  shows them and writes them back into the file.

  The window has the names of the client of windows in it: the number of
  the song in the album of it, the number of the disc it is on, the beats
  of a minute of it, the name of the song, the one who made it, the album
  it is in, the one who made the album, the year it came out, the kind of
  the song, the remark of it, the one who wrote it and the one who put it
  out.
*/

#include "metadata.h"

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
#include "../Winamp/playback/tag.h"
#include "../Winamp/text.h"
#include "../Winamp/skin/skin_window.h"

/*
  The window of the names of the songs.  It has the names of the songs that
  are chosen in the list in it, and they are written into the files of the
  songs when they are changed.
*/
@interface WinampMetadataWindow : NSWindow
{
  SkinWindow *player;

  NSTextField *trackField;
  NSTextField *discField;
  NSTextField *bpmField;
  NSTextField *titleField;
  NSTextField *artistField;
  NSTextField *albumField;
  NSTextField *albumArtistField;
  NSTextField *yearField;
  NSTextField *genreField;
  NSTextField *commentField;
  NSTextField *composerField;
  NSTextField *publisherField;

  /* the songs whose names are in the window */
  std::vector<std::wstring> files;
}

- (id)initWithPlayer:(SkinWindow *)thePlayer;

@end

/*
  The text of the wide characters as the text of the system.
*/
static std::string NarrowOfWide(const std::wstring &text)
{
  return Utf8FromWide(text);
}

@implementation WinampMetadataWindow

- (id)initWithPlayer:(SkinWindow *)thePlayer
{
  self = [super initWithContentRect:NSMakeRect(0, 0, 520, 420)
                            styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
                              backing:NSBackingStoreBuffered
                                defer:NO];

  if (!self)
    return nil;

  player = thePlayer;

  [self setTitle:@"Edit Metadata"];
  [self center];

  NSView *content = [self contentView];

  /* the numbers of the song */
  trackField = [self addField:content name:@"Track #"
                     labelAt:NSMakePoint(20, 375) fieldAt:NSMakePoint(85, 375) width:55];
  discField = [self addField:content name:@"Disc #"
                    labelAt:NSMakePoint(160, 375) fieldAt:NSMakePoint(215, 375) width:55];
  bpmField = [self addField:content name:@"BPM"
                   labelAt:NSMakePoint(290, 375) fieldAt:NSMakePoint(340, 375) width:55];

  /* the names of the song */
  titleField = [self addField:content name:@"Title"
                     labelAt:NSMakePoint(20, 340) fieldAt:NSMakePoint(110, 340) width:380];
  artistField = [self addField:content name:@"Artist"
                      labelAt:NSMakePoint(20, 310) fieldAt:NSMakePoint(110, 310) width:380];
  albumField = [self addField:content name:@"Album"
                     labelAt:NSMakePoint(20, 280) fieldAt:NSMakePoint(110, 280) width:380];
  albumArtistField = [self addField:content name:@"Album Artist"
                          labelAt:NSMakePoint(20, 250) fieldAt:NSMakePoint(110, 250) width:380];
  yearField = [self addField:content name:@"Year"
                    labelAt:NSMakePoint(20, 220) fieldAt:NSMakePoint(110, 220) width:90];
  genreField = [self addField:content name:@"Genre"
                     labelAt:NSMakePoint(220, 220) fieldAt:NSMakePoint(280, 220) width:210];

  /* the remark of the song */
  commentField = [self addField:content name:@"Comment"
                      labelAt:NSMakePoint(20, 140) fieldAt:NSMakePoint(110, 140) width:380];
  [commentField setFrame:NSMakeRect(110, 140, 380, 60)];
  [[commentField cell] setUsesSingleLineMode:NO];
  [[commentField cell] setWraps:YES];

  composerField = [self addField:content name:@"Composer"
                       labelAt:NSMakePoint(20, 110) fieldAt:NSMakePoint(110, 110) width:380];
  publisherField = [self addField:content name:@"Publisher"
                        labelAt:NSMakePoint(20, 80) fieldAt:NSMakePoint(110, 80) width:380];

  NSButton *autoTag = [[NSButton alloc] initWithFrame:NSMakeRect(20, 20, 90, 28)];
  [autoTag setTitle:@"Auto-Tag"];
  [autoTag setBezelStyle:NSBezelStyleRounded];
  [autoTag setTarget:self];
  [autoTag setAction:@selector(autoTag:)];
  [content addSubview:autoTag];

  NSButton *ok = [[NSButton alloc] initWithFrame:NSMakeRect(430, 20, 70, 28)];
  [ok setTitle:@"OK"];
  [ok setBezelStyle:NSBezelStyleRounded];
  [ok setKeyEquivalent:@"\r"];
  [ok setTarget:self];
  [ok setAction:@selector(writeNames)];
  [content addSubview:ok];

  NSButton *cancel = [[NSButton alloc] initWithFrame:NSMakeRect(350, 20, 70, 28)];
  [cancel setTitle:@"Cancel"];
  [cancel setBezelStyle:NSBezelStyleRounded];
  [cancel setKeyEquivalent:@"\033"];
  [cancel setTarget:self];
  [cancel setAction:@selector(closeWindow)];
  [content addSubview:cancel];

  [self readNames];

  return self;
}

/*
  A box that a name is written in is put into the window.
*/
- (NSTextField *)addField:(NSView *)content name:(NSString *)name
                   labelAt:(NSPoint)labelWhere fieldAt:(NSPoint)fieldWhere width:(int)width
{
  NSTextField *label = [NSTextField labelWithString:name];
  [label setFrame:NSMakeRect(labelWhere.x, labelWhere.y, 90, 20)];
  [content addSubview:label];

  NSTextField *field = [[NSTextField alloc] initWithFrame:NSMakeRect(fieldWhere.x, fieldWhere.y, width, 20)];
  [content addSubview:field];

  return field;
}

/*
  The names of the songs that are chosen are read out of the files of them.
*/
- (void)readNames
{
  files.clear();

  Playback *playback = player ? player->getPlayback() : nullptr;
  Playlist *list = playback ? playback->getPlaylist() : nullptr;

  if (!list)
    return;

  SongTag names;

  for (int i = 0; i < list->getCount(); i++)
  {
    if (!list->isSelected(i))
      continue;

    const wchar_t *file = list->getFile(i);
    if (!file || !file[0])
      continue;

    files.push_back(file);

    /* the names of the first song that is chosen are shown */
    if (files.size() > 1)
      continue;

    SongTag tag;
    if (!TagRead(file, &tag))
      continue;

    [self setText:titleField value:tag.title];
    [self setText:artistField value:tag.artist];
    [self setText:albumField value:tag.album];
    [self setText:albumArtistField value:tag.albumArtist];
    [self setText:yearField value:tag.year];
    [self setText:genreField value:tag.genre];
    [self setText:commentField value:tag.comment];
    [self setText:composerField value:tag.composer];
    [self setText:publisherField value:tag.publisher];

    [self setNumber:trackField value:tag.track];
    [self setNumber:discField value:tag.disc];
    [self setNumber:bpmField value:tag.bpm];
  }
}

/*
  The text of a box of the window is put into it.
*/
- (void)setText:(NSTextField *)field value:(const std::string &)value
{
  if (!field)
    return;

  NSString *text = [NSString stringWithUTF8String:value.c_str()];
  [field setStringValue:text ? text : @""];
}

/*
  A number of the song is put into the box of it.
*/
- (void)setNumber:(NSTextField *)field value:(int)value
{
  if (!field)
    return;

  [field setStringValue:[NSString stringWithFormat:@"%d", value]];
}

/*
  The names of a song are made out of the name of its file, when it tags a
  song by itself: the number of the song in the album of it, the one who
  made it and the name of it.  The names that are in the file are not
  changed.
*/
- (void)autoTag:(id)sender
{
  if (files.empty())
    return;

  const wchar_t *file = files[0].c_str();

  /* the name of the file without the directory of it and without the
     ending of it */
  std::wstring name;
  {
    const wchar_t *start = file;
    for (const wchar_t *at = file; *at; at++)
    {
      if (*at == '/' || *at == '\\')
        start = at + 1;
    }

    for (const wchar_t *at = start; *at; at++)
    {
      if (*at == '.')
        break;

      name += *at;
    }
  }

  /* the names of the song are made out of the name of the file */
  SongTag names;
  if (!NamesFromFileName(NarrowOfWide(name), &names))
    return;

  /* the names that are in the file are not changed */
  if (!names.artist.empty())
    [self setText:artistField value:names.artist];
  if (!names.title.empty())
    [self setText:titleField value:names.title];
  if (names.track > 0)
    [self setNumber:trackField value:names.track];
}

/*
  The names that are written in the window are written into the files of the
  songs.
*/
- (void)writeNames
{
  SongTag names;

  names.title = [self textOf:titleField];
  names.artist = [self textOf:artistField];
  names.album = [self textOf:albumField];
  names.albumArtist = [self textOf:albumArtistField];
  names.year = [self textOf:yearField];
  names.genre = [self textOf:genreField];
  names.comment = [self textOf:commentField];
  names.composer = [self textOf:composerField];
  names.publisher = [self textOf:publisherField];

  names.track = [self numberOf:trackField];
  names.disc = [self numberOf:discField];
  names.bpm = [self numberOf:bpmField];

  for (size_t i = 0; i < files.size(); i++)
    TagWrite(files[i].c_str(), &names);

  /* the names of the songs of the list are read again */
  Playback *playback = player ? player->getPlayback() : nullptr;
  Playlist *list = playback ? playback->getPlaylist() : nullptr;

  if (list)
  {
    for (size_t i = 0; i < files.size(); i++)
    {
      for (int j = 0; j < list->getCount(); j++)
      {
        const wchar_t *file = list->getFile(j);
        if (!file || wcscmp(file, files[i].c_str()) != 0)
          continue;

        /* the name of the song comes out of the file again */
        SongTag tag;
        if (TagRead(file, &tag) && !tag.title.empty())
        {
          std::wstring title = WideFromUtf8(tag.title);

          list->setInfo(j, title.c_str(), list->getLength(j));
        }
      }
    }
  }

  if (player)
    player->getPlaylistWindow()->songsChanged();

  [self close];
}

/*
  The text of a box of the window is taken out of it.
*/
- (std::string)textOf:(NSTextField *)field
{
  NSString *text = [field stringValue];
  if (!text)
    return std::string();

  return text.UTF8String ? text.UTF8String : std::string();
}

/*
  The number of a box of the window is taken out of it.
*/
- (int)numberOf:(NSTextField *)field
{
  NSString *text = [field stringValue];
  if (!text || !text.length)
    return 0;

  return [text intValue];
}

- (void)closeWindow
{
  [self close];
}

@end

/*
  The window of the names of the songs opens, with the names of the songs
  that are chosen in the list of the songs.
*/
NSWindow *WinampShowMetadata(SkinWindow *window)
{
  @autoreleasepool
  {
    WinampMetadataWindow *editor = [[WinampMetadataWindow alloc] initWithPlayer:window];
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
