/*
  The window of the player with the classic skin.

  The window is drawn by the skin renderer, and the mouse is given to it,
  so that the controls of the skin work.  The drawing goes into a buffer
  of its own, and the buffer is put on the display when the window
  paints.
*/

#include <bfc/wasabi_std_wnd.h>
#include <api/wnd/api_window.h>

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
#include "skin_archive.h"
#include "skin_artwork.h"
#include "skin_cursor.h"
#include "skin_menu.h"
#include "skin_window.h"

#include "../playback/tag.h"
#include "../text.h"
#include "../apple_text.h"

#include <bfc/wasabi_std.h>
#include <bfc/std_keyboard.h>


/*
  The names of the port are wide, but the text of the system is in the
  bytes of the file.
*/
static std::string WideToUtf8(const std::wstring &text)
{
  return Utf8FromWide(text);
}

/*
  The gain of the song and of the album of it are written out of the tags
  of the file.
*/
static std::string GainInText(const std::string &gain)
{
  if (gain.empty())
    return "not present";

  /* the text of the gain is a number of decibels */
  if (gain.find_first_of("0123456789") == std::string::npos)
    return gain;

  return Utf8FromNSString([NSString stringWithFormat:@"%.2f dB", strtod(gain.c_str(), nullptr)]);
}

/*
  The windows of the equalizer and of the playlist tell the window of the
  player when they are closed, and the playlist asks for songs that are
  put in the list.
*/
static void OnWindowSnap(void *context, HWND moving, int *x, int *y, int width, int height, bool shift);
static void OnWindowSizeChanged(void *context, HWND window, int difference);

static void OnEqualizerClosed(void *context)
{
  ((SkinWindow *)context)->closeEqualizer();
}

static void OnPlaylistClosed(void *context)
{
  ((SkinWindow *)context)->closePlaylist();
}

/* the files are put in the list of the player */
static void OnAddFiles(void *context)
{
  ((SkinWindow *)context)->addFilesToPlaylist();
}

/* the songs of a folder are put in the list of the player */
static void OnAddFolder(void *context)
{
  ((SkinWindow *)context)->addFolderToPlaylist();
}

/* the location that is put in the list of the player is told to the
   window of the player */
static void OnAddURL(void *context)
{
  ((SkinWindow *)context)->doAction(SkinWindow::ACTION_ADD_URL);
}

/*
  The value of a band of the sound is shown in the window of the player.  The name of the
  song comes back when the text of it is empty.
*/
static void OnEqValue(void *context, const wchar_t *text)
{
  ((SkinWindow *)context)->setEqValue(text);
}

/*
  The actions of the list of the songs are done by the object that has
  the window of the player.
*/
static void OnPlaylistAction(void *context, int action)
{
  SkinWindow *window = (SkinWindow *)context;

  switch (action)
  {
    case SkinPlaylistWindow::ACTION_ADD_URL:
      window->doAction(SkinWindow::ACTION_ADD_URL);
      break;

    case SkinPlaylistWindow::ACTION_OPEN_URL:
      window->doAction(SkinWindow::ACTION_OPEN_URL);
      break;

    case SkinPlaylistWindow::ACTION_EDIT_ENTRY:
      window->doAction(SkinWindow::ACTION_EDIT_ENTRY);
      break;

    case SkinPlaylistWindow::ACTION_JUMP_TO_FILE:
      window->doAction(SkinWindow::ACTION_JUMP_TO_FILE);
      break;

    case SkinPlaylistWindow::ACTION_REFRESH_SKIN:
      window->doAction(SkinWindow::ACTION_REFRESH_SKIN);
      break;

    case SkinPlaylistWindow::ACTION_SEARCH:
      window->doAction(SkinWindow::ACTION_SEARCH);
      break;

    case SkinPlaylistWindow::ACTION_OPEN_PLAYLIST:
      window->doAction(SkinWindow::ACTION_OPEN_PLAYLIST);
      break;

    case SkinPlaylistWindow::ACTION_SAVE_PLAYLIST:
      window->doAction(SkinWindow::ACTION_SAVE_PLAYLIST);
      break;

    case SkinPlaylistWindow::ACTION_TIME_DISPLAY:
      window->setTimeLeftMode(!window->isTimeLeftMode());
      window->refresh();
      break;

    case SkinPlaylistWindow::ACTION_BOOKMARK:
      window->doAction(SkinWindow::ACTION_BOOKMARK_SONGS);
      break;

    case SkinPlaylistWindow::ACTION_FILE_INFO:
      window->doAction(SkinWindow::ACTION_FILE_INFO);
      break;

    case SkinPlaylistWindow::ACTION_GENERATE_HTML:
      window->doAction(SkinWindow::ACTION_GENERATE_HTML);
      break;

    case SkinPlaylistWindow::ACTION_ALWAYS_ON_TOP:
      window->doAction(SkinWindow::ACTION_ALWAYS_ON_TOP);
      break;

    case SkinPlaylistWindow::ACTION_EXPLORE_FOLDER:
      window->doAction(SkinWindow::ACTION_EXPLORE_FOLDER);
      break;

    case SkinPlaylistWindow::ACTION_SKIN_BROWSER:
      window->doAction(SkinWindow::ACTION_SKIN_BROWSER);
      break;

    case SkinPlaylistWindow::ACTION_REBUILD_TITLES:
      window->doAction(SkinWindow::ACTION_REBUILD_TITLES);
      break;
  	default:
  		break;
  }
}

SkinWindow::SkinWindow()
  : hwnd(0),
    playback(nullptr),
    equalizerOpen(false),
    playlistOpen(false),
    pressedButton(-1),
    buffer(0),
    draggingWindow(false),
    mouseDown(false),
    dragMouseX(0),
    dragMouseY(0),
    dragWindowX(0),
    dragWindowY(0),
    modifierFlags(0),
    onAction(nullptr),
    actionContext(nullptr),
    alwaysOnTop(false),
    randomSkin(false),
    eqdsize(true),
    oldSchoolPlaylistButtons(false),
    hidden(false),
    equalizerPresets(nullptr),
    bookmarks(nullptr),
    savedPlaylistX(-1),
    savedPlaylistY(-1),
    savedPlaylistWidth(0),
    savedPlaylistHeight(0),
    savedPlaylistShaded(false),
    savedPlaylistOpen(false),
    savedEqualizerX(-1),
    savedEqualizerY(-1),
    savedEqualizerWidth(0),
    savedEqualizerHeight(0),
    savedEqualizerShaded(false),
    savedEqualizerOpen(false)
{
  skinDirectory[0] = 0;
  builtinDirectory[0] = 0;
}

SkinWindow::~SkinWindow()
{
  if (buffer)
    SkinDeleteDC(buffer);
}

bool SkinWindow::create(const wchar_t *skinDirectory, const wchar_t *builtinDirectory)
{
  /* a skin that is not there is the skin that is built into the player */
  skinDirectory = SkinDirectoryInUse(skinDirectory, builtinDirectory);

  if (!skin.load(skinDirectory, builtinDirectory))
    return false;

  /* the directories of the skin are kept, the windows of the equalizer
     and of the playlist read their bitmaps out of them */
  {
    size_t at = 0;
    for (; skinDirectory[at] && at < sizeof(this->skinDirectory) / sizeof(*this->skinDirectory) - 1; at++)
      this->skinDirectory[at] = skinDirectory[at];
    this->skinDirectory[at] = 0;

    at = 0;
    for (; skinDirectory[at] && at < sizeof(this->skinSource) / sizeof(*this->skinSource) - 1; at++)
      this->skinSource[at] = skinDirectory[at];
    this->skinSource[at] = 0;

    at = 0;
    for (; builtinDirectory[at] && at < sizeof(this->builtinDirectory) / sizeof(this->builtinDirectory[0]) - 1; at++)
      this->builtinDirectory[at] = builtinDirectory[at];
    this->builtinDirectory[at] = 0;
  }

  /* the cursors of the pointer of the mouse come with the skin */
  SkinCursorsLoad(this->skinDirectory, this->builtinDirectory);

  RECT rect;
  rect.left = 120;
  rect.top = 120;
  rect.right = 120 + SKIN_WINDOW_WIDTH;
  rect.bottom = 120 + SKIN_WINDOW_HEIGHT;

  hwnd = Wasabi::Std::Wnd::createWnd(&rect, 1, 1 /* takes the files that are dropped on it */, 0, 0, this);
  if (!hwnd)
    return false;

  Wasabi::Std::Wnd::setWndName(hwnd, L"Winamp");

  /* the buffer the window is drawn into */
  buffer = SkinCreateDCForContext(nullptr, SKIN_WINDOW_WIDTH, SKIN_WINDOW_HEIGHT);
  if (!buffer)
    return false;

  applyRegion();

  Wasabi::Std::Wnd::showWnd(hwnd);
  return true;
}

/*
  The window is hidden, when
  the close button is pressed with the shift key held down: the player
  keeps playing and the window comes back when it is asked for.
*/
void SkinWindow::setHidden(bool hidden)
{
  this->hidden = hidden;

  if (!hwnd)
    return;

  if (hidden)
    Wasabi::Std::Wnd::hideWnd(hwnd);
  else
  {
    Wasabi::Std::Wnd::showWnd(hwnd);
    positionWindows();
  }
}

/*
  Another skin is loaded, when another skin is chosen: the window is drawn with the new skin
  and the shape of it is made again.
*/
bool SkinWindow::loadSkin(const wchar_t *skinDirectory)
{
  if (!skinDirectory || !skinDirectory[0])
    return false;

  /*
    A skin that comes as an archive is unpacked into a directory of its
    own, in a folder of its own beside the archive, and the skin is read
    out of that directory.  The client of windows has such skins as
    well.
  */
  wchar_t unpacked[1024];
  const wchar_t *directory = skinDirectory;

  {
    std::string archive = Utf8FromWide(skinDirectory);
    if (SkinArchive::IsArchive(archive.c_str()))
    {
      /* the folder the archive is unpacked into, beside it */
      std::string folder = SkinArchive::UnpackFolder(archive.c_str());

      char path[1024];
      if (!SkinArchive::UnpackToSkinDirectory(archive.c_str(), folder.c_str(), path, sizeof(path)))
        return false;

      std::wstring made = WideFromUtf8(path);
      if (made.empty())
        return false;

      size_t at = 0;
      for (; at < made.size() && at < sizeof(unpacked) / sizeof(unpacked[0]) - 1; at++)
        unpacked[at] = made[at];
      unpacked[at] = 0;

      directory = unpacked;
    }
  }

  /*
    The skin has the bitmap of the window of the player in it, or it is
    not a skin, and the skin that is in use is kept as it is.
  */
  if (!SkinHasMainBitmap(Utf8FromWide(directory)))
    return false;

  /* the skin is read out of its directory */
  if (!skin.load(directory, builtinDirectory))
    return false;

  /* the directory of the skin is kept, for the settings of the player */
  size_t at = 0;
  for (; directory[at] && at < sizeof(this->skinDirectory) / sizeof(this->skinDirectory[0]) - 1; at++)
    this->skinDirectory[at] = directory[at];
  this->skinDirectory[at] = 0;

  /* the path the skin was taken from is kept as well, so that the skin
     that is in use is not taken again */
  at = 0;
  for (; skinDirectory[at] && at < sizeof(this->skinSource) / sizeof(this->skinSource[0]) - 1; at++)
    this->skinSource[at] = skinDirectory[at];
  this->skinSource[at] = 0;

  /* the cursors of the pointer of the mouse come with the skin */
  SkinCursorsLoad(this->skinDirectory, this->builtinDirectory);

  /*
    The windows of the equalizer and of the list read their bitmaps out
    of the skin as well.  They are read again even when they are closed,
    for a window that is opened later is made of the skin that is in use
    then, and not of the one that was in use before.
  */
  if (equalizerWindow.hwnd)
  {
    equalizerWindow.reload(directory, builtinDirectory);
    if (equalizerOpen)
      equalizerWindow.refresh();
  }

  if (playlistWindow.hwnd)
  {
    playlistWindow.reload(directory, builtinDirectory);
    if (playlistOpen)
      playlistWindow.songsChanged();
  }

  /* the shape of the window is made again */
  applyRegion();

  skin.refresh();
  Wasabi::Std::Wnd::invalidateRect(hwnd, nullptr);

  return true;
}

/*
  The skin of the player is read again, when the key of it is pressed.
*/
bool SkinWindow::reloadSkin()
{
  if (!skinDirectory[0])
    return false;

  return loadSkin(skinDirectory);
}

/*
  The bookmarks that are in the file are read out of it.
*/
std::vector<Bookmark> SkinWindow::getBookmarks() const
{
  if (!bookmarks)
    return std::vector<Bookmark>();

  return bookmarks->list();
}

/*
  The directory of the skins that are installed is kept, for the skin of
  the player can be another one when the switch of the random skin is on.
*/
void SkinWindow::setSkinsDirectory(const wchar_t *directory)
{
  size_t at = 0;
  for (; directory && directory[at] && at < sizeof(skinsDirectory) / sizeof(skinsDirectory[0]) - 1; at++)
    skinsDirectory[at] = directory[at];
  skinsDirectory[at] = 0;
}

/*
  A song begins.  The skin of the player is another one when the switch
  of the random skin is on.
*/
static void OnSongStarted(void *context)
{
  SkinWindow *window = (SkinWindow *)context;
  if (!window)
    return;

  window->randomSkinPlayed();

  /*
    The list of the songs is brought to the song that plays, the same
    way the client of windows brings it.
  */
  if (window->isPlaylistOpen() && window->getPlayback())
    window->getPlaylistWindow()->scrollToSong(window->getPlayback()->getPlaylist()->getCurrent());
}

/*
  Another skin is taken out of the directory of the skins, when a song begins and the switch of
  the random skin is on.
*/
void SkinWindow::randomSkinPlayed()
{
  if (!randomSkin || !skinsDirectory[0])
    return;

  std::wstring chosen = SkinRandom(skinsDirectory);
  if (chosen.empty())
    return;

  /* the skin that is in use is not taken again */
  if (chosen == skinDirectory || chosen == skinSource)
    return;

  loadSkin(chosen.c_str());
}

/*
  The window of the player is told when a song begins, so that the skin
  of the player can be another one when the switch of the random skin is
  on.
*/
void SkinWindow::setPlayback(Playback *thePlayback)
{
  playback = thePlayback;

  if (playback)
  {
    playback->setOnSongStarted(OnSongStarted, this);

    /*
      The window of the list of the songs has the list of it from the
      start, so that the list can be written and read even when the
      window of it is not open yet.
    */
    playlistWindow.setPlaylist(playback->getPlaylist());
  }
}

/*
  The files that were dropped on the window of the player take the place
  of the songs of the list, and they start to play.  The shift key is
  held down, the files are added to the list and nothing plays, the same
  way the client of windows does it.
*/
void SkinWindow::handleDroppedFiles(const std::vector<std::wstring> &names, int flags)
{
  if (!playback || names.empty())
    return;

  std::vector<const wchar_t *> paths;
  paths.reserve(names.size());
  for (size_t i = 0; i < names.size(); i++)
    paths.push_back(names[i].c_str());

  bool add = (flags & MK_SHIFT) != 0;

  if (!add)
  {
    /* the list of the songs is emptied before the files go in */
    playback->getPlaylist()->clear();
  }

  /*
    The files go to the end of the list of the songs.
  */
  playback->addFilesAt(playback->getFileCount(), &paths[0], (int)paths.size());

  if (!add && playback->getFileCount())
    playback->playFile(0);

  playlistWindow.songsChanged();
}

/*
  The plugin of the visualiser that draws the sound of the song in a
  window of its own.  An empty name means that the analyser of the
  player is used.
*/
void SkinWindow::setVisPlugin(const wchar_t *name)
{
  if (!playback)
    return;

  playback->setVisPlugin(name);

  /* the plugin is told about the window of the player */
  bool up = playback->startVisPlugin(hwnd);

  skin.getState()->visPlugin = up ? 1 : 0;

  /* the analyser of the player is drawn again when the plugin is gone */
  skin.drawAnalyser();
  Wasabi::Std::Wnd::invalidateRect(hwnd, nullptr);
}

/*
  The plugin of the visualiser is let go of and taken up again, the same
  way the client of windows does it with the switch of it.
*/
void SkinWindow::toggleVisPlugin()
{
  if (!playback)
    return;

  bool up = playback->toggleVisPlugin(hwnd);

  skin.getState()->visPlugin = up ? 1 : 0;

  /* the analyser of the player is drawn again when the plugin is gone */
  skin.drawAnalyser();
  Wasabi::Std::Wnd::invalidateRect(hwnd, nullptr);
}

/*
  The plugin of the visualiser is told to show its own window of
  settings.
*/
void SkinWindow::configureVisPlugin()
{
  if (!playback)
    return;

  playback->configureVisPlugin();
}

/*
  The name of the plugin of the visualiser that is used.
*/
const wchar_t *SkinWindow::getVisPlugin() const
{
  if (!playback)
    return L"";

  return playback->getVisPlugin();
}

/*
  The shape of the window comes out of the region.txt of the skin.  The
  window layer of the player turns the region into the shape of the
  window.  A window that is rolled up has no shape, for it is a bar.
*/
void SkinWindow::applyRegion()
{
  if (!hwnd)
    return;

  if (skin.isShaded())
  {
    Wasabi::Std::Wnd::setWndRegion(hwnd, nullptr, TRUE);
    return;
  }

  CGPathRef path = skin.createRegionPath();
  if (path)
  {
    Wasabi::Std::Wnd::setWndRegion(hwnd, (OSREGIONHANDLE)path, TRUE);
    CGPathRelease(path);
  }
  else
  {
    /*
      A skin without a region.txt has the whole window, so the shape of the
      skin that was in use before is taken away.
    */
    Wasabi::Std::Wnd::setWndRegion(hwnd, nullptr, TRUE);
  }
}

/*
  The window is rolled up into a bar, or it is made the size it was
  again.  The bar of the title shows the name of the song and the time of
  it.
*/
void SkinWindow::toggleShade()
{
  if (!hwnd)
    return;

  int oldHeight = getHeight();

  /* the place of the window before it is made another size */
  RECT oldRect;
  Wasabi::Std::Wnd::getWindowRect(hwnd, &oldRect);

  skin.getState()->windowShade = skin.isShaded() ? 0 : 1;

  int newHeight = getHeight();

  /* the buffer the window is drawn into is made again in the new size */
  if (buffer)
  {
    SkinDeleteDC(buffer);
    buffer = SkinCreateDCForContext(nullptr, getWidth(), getHeight());
  }

  RECT window;
  Wasabi::Std::Wnd::getWindowRect(hwnd, &window);

  Wasabi::Std::Wnd::setWndPos(hwnd, nullptr, window.left, window.top,
                              getWidth(), getHeight(),
                              1 /* no z order */, 1 /* no activate */,
                              0, 0 /* move */, 0 /* resize */);

  /*
    The windows of the player that are put against the bottom of this
    one are put against it again, the same way the client of windows
    does it: a window that is rolled up into a bar is as high as a bar.
  */
  moveDockedWindows(hwnd, oldRect, 0, newHeight - oldHeight);

  applyRegion();

  skin.refresh();
  Wasabi::Std::Wnd::invalidateRect(hwnd, nullptr);
}

/*
  The menu of the player opens under the button of the menu of the title
  bar.  It has the things that are done the most in it: the files that
  are played, the list of the songs and the equalizer.
*/
void SkinWindow::showMenu(int x, int y)
{
  NSWindow *window = (__bridge NSWindow *)hwnd;
  if (!window)
    return;

  NSView *view = window.contentView;
  if (!view)
    return;

  NSMenu *menu = SkinCreatePlayerMenu(this);

  /* the menu opens where the button is */
  NSPoint place = SkinMenuPlace(view, x, y, isDoubleSize() ? 2 : 1);
  [menu popUpMenuPositioningItem:nil atLocation:place inView:view];
}

/*
  The value of a band of the sound is shown in the window of the player.  The name of the
  song comes back when the text of it is empty.
*/
void SkinWindow::setEqValue(const wchar_t *text)
{
  SkinState *state = skin.getState();

  if (!text || !text[0])
  {
    state->eqValue[0] = 0;
    refresh();
    return;
  }

  wcsncpy(state->eqValue, text, (int)sizeof(state->eqValue) / sizeof(*state->eqValue) - 1);
  state->eqValue[(int)sizeof(state->eqValue) / sizeof(*state->eqValue) - 1] = 0;

  refresh();
}

/*
  The action of the player is done by the object that has the window of
  it.
*/
void SkinWindow::doAction(int action)
{
  if (onAction)
    onAction(actionContext, action);
}

/*
  A button of the clutter bar does its work.  The clutter bar is the
  little row of buttons at the left of the window: it has the options
  of the player in it.
*/
void SkinWindow::clutterButton(int which)
{
  NSWindow *window = (__bridge NSWindow *)hwnd;
  NSView *view = window ? window.contentView : nil;

  switch (which)
  {
    case 0:
    {
      /* the options of the player */
      if (!view)
        break;

      NSMenu *menu = SkinCreateOptionsMenu(this);
      NSPoint place = SkinMenuPlace(view, 11, 24, isDoubleSize() ? 2 : 1);
      [menu popUpMenuPositioningItem:nil atLocation:place inView:view];
      break;
    }

    case 1:
      /* the window that is always in front of the other windows */
      setAlwaysOnTop(!isAlwaysOnTop());
      break;

    case 2:
      /* the information of the song that plays */
      showFileInfo();
      break;

    case 3:
      /* the window that is twice the size */
      setDoubleSize(!isDoubleSize());
      break;

    case 4:
    {
      /* the sound of the player */
      if (!view)
        break;

      NSMenu *menu = SkinCreateVisualisationMenu(this);
      NSPoint place = SkinMenuPlace(view, 11, 56, isDoubleSize() ? 2 : 1);
      [menu popUpMenuPositioningItem:nil atLocation:place inView:view];
      break;
    }
  	default:
  		break;
  }
}

/*
  The window of the information of the song.  It has the information of
  the song in it and the button that opens the window of the artwork of
  it.
*/
@interface WinampFileInfoWindow : NSWindow
{
  /* the file of the song */
  std::wstring file;

  /* the pages of the window, and the buttons that show them */
  NSMutableArray *pages;
  NSMutableArray *tabs;

  /* the place of the page of the window */
  NSView *content;
}

- (id)initWithFile:(const wchar_t *)theFile;

/* the window of the artwork of the song opens */
- (void)showArtwork:(id)sender;

/* a page of the window is made */
- (NSView *)addPage:(NSString *)name;

/* the buttons of the pages */
- (NSArray *)tabs;

/* a page is shown */
- (void)selectTab:(id)sender;

@end

@implementation WinampFileInfoWindow

- (id)initWithFile:(const wchar_t *)theFile
{
  self = [super initWithContentRect:NSMakeRect(0, 0, 460, 520)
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

  return self;
}

/*
  The pages of the window are in a list of them.  The page is a view of
  its own, and the button that shows it is in the row of the buttons of
  the window.
*/
- (NSView *)addPage:(NSString *)name
{
  NSView *view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 440, 440)];
  [pages addObject:view];

  /* the button of the page is in the row of the buttons */
  NSButton *tab = [[NSButton alloc] initWithFrame:NSMakeRect(0, 0, 100, 22)];
  [tab setTitle:name];
  [tab setBezelStyle:NSBezelStyleRegularSquare];
  [tab setTarget:self];
  [tab setAction:@selector(selectTab:)];
  [tab setTag:(int)pages.count - 1];

  [tabs addObject:tab];

  /* the button of the page is put in the window in a row */
  CGFloat x = 10 + (CGFloat)(pages.count - 1) * 105;
  [tab setFrame:NSMakeRect(x, 485, 100, 22)];
  [content addSubview:tab];

  return view;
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
  [page setFrame:NSMakeRect(10, 10, 440, 440)];
  [content addSubview:page];

  for (NSButton *tab in tabs)
    [tab setBezelStyle:NSBezelStyleRegularSquare];

  [sender setBezelStyle:NSBezelStyleTexturedRounded];
}

/* the buttons of the pages */
- (NSArray *)tabs
{
  return tabs;
}

/*
  The window of the artwork of the song opens.
*/
- (void)showArtwork:(id)sender
{
  if (file.empty())
    return;

  WinampShowArtwork(file.c_str());
}

@end

/*
  A window with the information of the song that plays opens, the same
  way the client of windows opens it.
*/
NSWindow *SkinWindow::showFileInfo()
{
  if (!playback)
    return nullptr;

  Playlist *list = playback->getPlaylist();
  int current = list->getCurrent();
  if (current < 0)
    return nullptr;

  const wchar_t *file = list->getFile(current);
  if (!file || !file[0])
    return nullptr;

  /* the name of the song and how long it is */
  std::wstring title = list->getTitle(current);
  int length = list->getLength(current);

  /* the way to the file */
  std::wstring path = file;
  size_t at = path.find_last_of(L"/\\");
  std::string name;
  if (at == std::wstring::npos)
  {
    name = WideToUtf8(path);
    path = L"";
  }
  else
  {
    name = WideToUtf8(path.substr(at + 1));
    path = path.substr(0, at);
  }

  std::string folder = WideToUtf8(path);

  /* the size of the file */
  std::string size;
  {
    NSString *full = NSStringFromUtf8(folder);
    if (full)
    {
      NSString *whole = [full stringByAppendingPathComponent:NSStringFromUtf8(name)];
      NSFileManager *manager = [NSFileManager defaultManager];
      NSDictionary *attributes = [manager attributesOfItemAtPath:whole error:nil];
      unsigned long long bytes = [attributes fileSize];
      size = Utf8FromNSString([NSString stringWithFormat:@"%llu bytes", bytes]);
    }
  }

  /* the sound of the song */
  std::string sound;
  if (skin.getState()->mixrate > 0)
  {
    sound = Utf8FromNSString([NSString stringWithFormat:@"%d kHz, %d kbps",
                              skin.getState()->mixrate, skin.getState()->bitrate]);
  }

  /* the kind of the file of the song */
  std::string kind;
  {
    std::string path = Utf8FromWide(file);

    size_t dot = path.find_last_of('.');
    if (dot != std::string::npos)
    {
      for (size_t at = dot + 1; at < path.size(); at++)
      {
        char letter = path[at];
        if (letter >= 'A' && letter <= 'Z')
          letter = (char)(letter - 'A' + 'a');

        kind += letter;
      }
    }
  }

  /* the number of the channels of the song */
  std::string channels;
  {
    int count = skin.getState()->monoStereo;
    if (count == 1)
      channels = "Mono";
    else if (count >= 2)
      channels = "Stereo";
  }

  std::string time;
  if (length > 0)
    time = Utf8FromNSString([NSString stringWithFormat:@"%d:%02d", length / 60, length % 60]);

  /* the names of the song come out of the tags of the file */
  std::string nameOfSong;
  std::string artist;
  std::string album;
  std::string albumArtist;
  std::string year;
  std::string genre;
  std::string comment;
  std::string composer;
  std::string publisher;
  std::string track;
  std::string disc;
  std::string bpm;
  std::string replayGainTrack;
  std::string replayGainAlbum;
  int rating = -1;

  {
    SongTag tag;
    if (TagRead(file, &tag))
    {
      /*
        The name of the song is the one of the tags of the file, the same
        way the client of windows shows it.
      */
      if (!tag.title.empty())
        nameOfSong = tag.title;

      artist = tag.artist;
      album = tag.album;
      albumArtist = tag.albumArtist;
      year = tag.year;
      genre = tag.genre;
      comment = tag.comment;
      composer = tag.composer;
      publisher = tag.publisher;
      rating = tag.rating;
      replayGainTrack = tag.replayGainTrack;
      replayGainAlbum = tag.replayGainAlbum;

      /* the numbers of the song are written out of the numbers of them */
      if (tag.track > 0)
        track = Utf8FromNSString([NSString stringWithFormat:@"%d", tag.track]);
      if (tag.disc > 0)
        disc = Utf8FromNSString([NSString stringWithFormat:@"%d", tag.disc]);
      if (tag.bpm > 0)
        bpm = Utf8FromNSString([NSString stringWithFormat:@"%d", tag.bpm]);
    }
  }

  /* the window of the information */
  WinampFileInfoWindow *window = [[WinampFileInfoWindow alloc] initWithFile:file];
  if (!window)
    return nullptr;

  [window setTitle:@"File Info"];
  [window center];

  /* the page of the information of the song */
  NSView *content = [window addPage:@"Basic info"];

  NSTextField *fileField = [NSTextField labelWithString:NSStringFromUtf8(name)];
  [fileField setFrame:NSMakeRect(20, 430, 380, 20)];
  [fileField setFont:[NSFont boldSystemFontOfSize:13]];
  [content addSubview:fileField];

  NSTextField *folderField = [NSTextField labelWithString:NSStringFromUtf8(folder)];
  [folderField setFrame:NSMakeRect(20, 410, 380, 20)];
  [folderField setFont:[NSFont systemFontOfSize:11]];
  [folderField setTextColor:[NSColor grayColor]];
  [content addSubview:folderField];

  /* the rows of the information */
  struct Row
  {
    const char *name;
    std::string value;
  };

  std::vector<Row> rows;
  rows.push_back({"Title", nameOfSong.empty() ? WideToUtf8(title) : nameOfSong});
  rows.push_back({"Artist", artist});
  rows.push_back({"Album", album});
  rows.push_back({"Album Artist", albumArtist});
  rows.push_back({"Year", year});
  rows.push_back({"Genre", genre});
  rows.push_back({"Track #", track});
  rows.push_back({"Disc #", disc});
  rows.push_back({"BPM", bpm});
  rows.push_back({"Comment", comment});
  rows.push_back({"Composer", composer});
  rows.push_back({"Publisher", publisher});
  rows.push_back({"Length", time});
  rows.push_back({"Sound", sound});
  rows.push_back({"Format", kind});
  rows.push_back({"Channels", channels});
  rows.push_back({"Size", size});

  /* the gain of the song and of the album of it */
  if (!replayGainTrack.empty())
    rows.push_back({"Track Gain", GainInText(replayGainTrack)});

  if (!replayGainAlbum.empty())
    rows.push_back({"Album Gain", GainInText(replayGainAlbum)});

  if (rating >= 0)
  {
    std::string stars;
    for (int i = 0; i < rating; i++)
      stars += '*';

    rows.push_back({"Rating", stars});
  }

  int y = 375;
  for (size_t i = 0; i < rows.size(); i++)
  {
    if (rows[i].value.empty())
      continue;

    NSTextField *nameField = [NSTextField labelWithString:NSStringFromUtf8(rows[i].name)];
    [nameField setFrame:NSMakeRect(20, y, 80, 20)];
    [content addSubview:nameField];

    NSTextField *valueField = [NSTextField labelWithString:NSStringFromUtf8(rows[i].value)];
    [valueField setFrame:NSMakeRect(110, y, 300, 20)];
    [content addSubview:valueField];

    y -= 24;
  }

  /*
    The picture of the album of the song is in a page of its own, the
    same way the client of windows has it in the window of the
    information of the song.
  */
  {
    NSView *page = [window addPage:@"Artwork"];

    std::string data;
    std::string kind;

    if (TagReadPicture(file, &data, &kind) && !data.empty())
    {
      NSData *bytes = [NSData dataWithBytes:data.data() length:data.size()];
      NSImage *art = bytes ? [[NSImage alloc] initWithData:bytes] : nil;

      if (art)
      {
        NSImageView *picture = [[NSImageView alloc] initWithFrame:NSMakeRect(155, 240, 130, 160)];
        [picture setImage:art];
        [picture setImageScaling:NSImageScaleProportionallyUpOrDown];
        [page addSubview:picture];
      }
      else
      {
        NSTextField *none = [NSTextField labelWithString:@"The song has no picture of an album in it."];
        [none setFrame:NSMakeRect(20, 300, 400, 20)];
        [page addSubview:none];
      }
    }
    else
    {
      NSTextField *none = [NSTextField labelWithString:@"The song has no picture of an album in it."];
      [none setFrame:NSMakeRect(20, 300, 400, 20)];
      [page addSubview:none];
    }

    /*
      The window of the artwork of the song opens when the button of it
      is pressed.
    */
    NSButton *artwork = [[NSButton alloc] initWithFrame:NSMakeRect(155, 200, 130, 22)];
    [artwork setBezelStyle:NSBezelStyleRounded];
    [artwork setTitle:@"Artwork..."];
    [artwork setTarget:window];
    [artwork setAction:@selector(showArtwork:)];
    [page addSubview:artwork];
  }

  /* the first page of the window is shown. */
  [window selectTab:[window tabs].firstObject];

  /*
    The player is brought to the front first, for a window of an
    application that is not in front does not get the keyboard.
  */
  Wasabi::Std::Wnd::activateApp();

  [window makeKeyAndOrderFront:nil];

  return window;
}

/*
  The right button of the mouse opens a menu on the window of the player.
  Every part of the window has a menu of its own.
*/
void SkinWindow::showRightMenu(int x, int y)
{
  NSWindow *window = (__bridge NSWindow *)hwnd;
  if (!window)
    return;

  NSView *view = window.contentView;
  if (!view)
    return;

  NSMenu *menu = rightMenuAt(x, y);
  if (!menu)
    return;

  NSPoint place = SkinMenuPlace(view, x, y, isDoubleSize() ? 2 : 1);
  [menu popUpMenuPositioningItem:nil atLocation:place inView:view];
}

/*
  The menu that belongs to the place of the window that the mouse is on.
*/
NSMenu *SkinWindow::rightMenuAt(int x, int y)
{
  /* the name of the song */
  if (!skin.isShaded() && x >= 105 && x <= 266 && y >= 24 && y <= 35)
    return SkinCreateSongTitleMenu(this);

  /* the time of the song */
  if ((!skin.isShaded() && x >= 36 && x <= 96 && y >= 26 && y <= 39) ||
      (skin.isShaded() && x >= 129 && x <= 157 && y >= 3 && y <= 9))
    return SkinCreateTimeMenu(this);

  /* the place of the sound */
  if ((!skin.isShaded() && x >= 27 && x <= 99 && y >= 40 && y <= 61) ||
      (skin.isShaded() && x >= 78 && x <= 116 && y >= 4 && y <= 11))
    return SkinCreateVisualisationMenu(this);

  /* the buttons of the transport */
  if ((!skin.isShaded() && x >= 15 && x <= 130 && y >= 87 && y <= 106) ||
      (skin.isShaded() && x >= 167 && x <= 216 && y >= 3 && y <= 12))
  {
    int button;
    if (skin.isShaded())
      button = 5 - (x < 215) - (x < 204) - (x < 195) - (x < 186) - (x < 176);
    else
      button = 4 - (x < 107) - (x < 84) - (x < 60) - (x < 38);

    if (button >= 0 && button < SKIN_BUTTON_COUNT)
      return SkinCreateButtonMenu(this, button);
  }

  /* the place of the song */
  if (!skin.isShaded() && x >= 18 && x <= 263 && y >= 73 && y <= 81)
    return SkinCreateSeekMenu(this);

  /* the button that opens the files */
  if ((!skin.isShaded() && x >= 136 && x <= 158 && y >= 89 && y <= 105) ||
      (skin.isShaded() && x >= 215 && x <= 225 && y >= 3 && y <= 12))
    return SkinCreateEjectMenu();

  /* the switch of the shuffle */
  if (!skin.isShaded() && x >= 164 && x <= 211 && y >= 89 && y <= 104)
    return SkinCreateShuffleMenu(this);

  /* the switch of the repeat */
  if (!skin.isShaded() && x >= 211 && x <= 239 && y >= 89 && y <= 104)
    return SkinCreateRepeatMenu(this);

  /* the button of the equalizer */
  if (!skin.isShaded() && x >= 219 && x <= 242 && y >= 58 && y <= 70)
    return SkinCreateEqualizerButtonMenu(this);

  /* the button of the list of the songs */
  if (!skin.isShaded() && x >= 242 && x <= 265 && y >= 58 && y <= 70)
    return SkinCreatePlaylistButtonMenu(this);

  /* the rest of the window opens the menu of the player */
  return SkinCreatePlayerMenu(this);
}

/*
  Takes a picture of the window that is on the screen.  The window is
  asked to paint itself into an offscreen context, so this shows what the
  window server puts on the display.
*/
bool SkinWindow::snapshot(const char *path)
{
  NSWindow *window = (__bridge NSWindow *)hwnd;
  NSView *view = window.contentView;
  if (!view)
    return false;

  NSRect bounds = view.bounds;
  int width = (int)bounds.size.width;
  int height = (int)bounds.size.height;
  if (width <= 0 || height <= 0)
    return false;

  /* the window paints itself into the picture */
  NSBitmapImageRep *rep = [view bitmapImageRepForCachingDisplayInRect:bounds];
  if (!rep)
    return false;

  [view cacheDisplayInRect:bounds toBitmapImageRep:rep];

  CGImageRef image = [rep CGImage];
  if (!image)
    return false;
  /* the picture belongs to the rep, so it is kept here while it is used */
  CGImageRetain(image);

  CFStringRef pathString = CFStringCreateWithCString(NULL, path, kCFStringEncodingUTF8);
  CFURLRef url = CFURLCreateWithFileSystemPath(NULL, pathString, kCFURLPOSIXPathStyle, false);
  CFRelease(pathString);
  if (!url)
  {
    CGImageRelease(image);
    return false;
  }

  CGImageDestinationRef destination = CGImageDestinationCreateWithURL(url, CFSTR("public.png"), 1, NULL);
  CFRelease(url);
  if (!destination)
  {
    CGImageRelease(image);
    return false;
  }

  CGImageDestinationAddImage(destination, image, NULL);
  bool ok = CGImageDestinationFinalize(destination) != 0;

  CFRelease(destination);
  CGImageRelease(image);
  return ok;
}

/*
  The place of the window on the screen.  The player keeps it between the
  runs, so that the window comes back where it was left.
*/
void SkinWindow::getPosition(int *x, int *y)
{
  if (!hwnd)
    return;

  RECT window;
  Wasabi::Std::Wnd::getWindowRect(hwnd, &window);

  if (x) *x = window.left;
  if (y) *y = window.top;
}

void SkinWindow::setPosition(int x, int y)
{
  if (!hwnd)
    return;

  RECT window;
  Wasabi::Std::Wnd::getWindowRect(hwnd, &window);

  Wasabi::Std::Wnd::setWndPos(hwnd, nullptr, x, y,
                              window.right - window.left,
                              window.bottom - window.top,
                              1 /* no z order */, 1 /* no activate */,
                              0, 0 /* move */, 1 /* no resize */);
}

/*
  The time of the song is the time that is gone, or the time that is
  left.
*/
void SkinWindow::setTimeLeftMode(bool timeLeft)
{
  skin.getState()->timeLeftMode = timeLeft ? 1 : 0;

  refresh();
  Wasabi::Std::Wnd::invalidateRect(hwnd, nullptr);
}

/*
  The window of the player is always in front of the other windows.
*/
/*
  The tips of the windows of the player are shown.
*/
void SkinWindow::setTooltips(bool enabled)
{
  skin.getState()->tooltips = enabled ? 1 : 0;

  equalizerWindow.setTooltips(enabled);
  playlistWindow.setTooltips(enabled);
}

/*
  The pointers of the mouse change over the windows of the player, the
  same way the client of windows lets them change.
*/
void SkinWindow::setCursors(bool enabled)
{
  skin.getState()->skinnedCursors = enabled ? 1 : 0;

  equalizerWindow.setCursors(enabled);
  playlistWindow.setCursors(enabled);
}

/*
  The sound of the player goes louder and quieter, with the keys of the sound card.
*/
void SkinWindow::volumeUp()
{
  if (!playback)
    return;

  int volume = playback->getVolume() + 4;
  if (volume > 255) volume = 255;
  playback->setVolume(volume);
  skin.getState()->volume = volume;
  skin.refresh();
}

void SkinWindow::volumeDown()
{
  if (!playback)
    return;

  int volume = playback->getVolume() - 4;
  if (volume < 0) volume = 0;
  playback->setVolume(volume);
  skin.getState()->volume = volume;
  skin.refresh();
}

/*
  The bar of the title of the windows is dimmed when they are not in
  front, when the option of
  it is on.
*/
void SkinWindow::setDimTitleBar(bool dim)
{
  skin.getState()->dimTitleBar = dim;

  playlistWindow.setDimTitleBar(dim);
  equalizerWindow.setDimTitleBar(dim);

  refresh();
  Wasabi::Std::Wnd::invalidateRect(hwnd, nullptr);
}

void SkinWindow::setAlwaysOnTop(bool onTop)
{
  alwaysOnTop = onTop;

  /* the light of the clutter bar says that the window is in front */
  skin.getState()->alwaysOnTop = onTop ? 1 : 0;
  skin.drawClutter();

  updateWindowLevel();

  /* the playlist and the equalizer are in front too. */
  equalizerWindow.setAlwaysOnTop(onTop);
  playlistWindow.setAlwaysOnTop(onTop);

  Wasabi::Std::Wnd::invalidateRect(hwnd, nullptr);
}

/*
  The window of the player is in front of the other windows when the
  option of it is on and the player is in front.  A player that is in
  the background is not in front of the other windows.
*/
void SkinWindow::updateWindowLevel()
{
  NSWindow *window = (__bridge NSWindow *)hwnd;
  if (!window)
    return;

  bool onTop = alwaysOnTop && !droppedInBackground;
  [window setLevel:onTop ? NSFloatingWindowLevel : NSNormalWindowLevel];
}

/*
  The player is in the background, so the window of it is not in front
  of the other windows, when a full screen application is in front.
*/
void SkinWindow::setDroppedInBackground(bool dropped)
{
  droppedInBackground = dropped;

  updateWindowLevel();
}

/*
  The place of the mouse in the window.  The mouse of a window that is
  twice the size is twice as big, and the skin wants the place of it in
  the coordinates of the client of windows.
*/
void SkinWindow::mousePosition(int lParam, int *x, int *y)
{
  /*
    The place of the mouse is in the client of windows, and it can be
    outside of the window when the mouse is dragged out of it.
  */
  int mouseX = (int)(short)(lParam & 0xFFFF);
  int mouseY = (int)(short)((lParam >> 16) & 0xFFFF);

  if (isDoubleSize())
  {
    mouseX /= 2;
    mouseY /= 2;
  }

  if (x) *x = mouseX;
  if (y) *y = mouseY;
}

/*
  The cursor of the pointer of the mouse over the place of the mouse.

  The places of them are the ones of the client of windows: the bar of
  the sound is taken to the left and to the right, the place of the song
  is taken with the mouse, and the buttons of the title of the window
  have the shape that they have in the skin of the client of windows.
*/
int SkinWindow::cursorSlot(int x, int y)
{
  int action = skin.hitTest(x, y);

  /* the window that is rolled up into a bar has its own cursors */
  if (skin.getState()->windowShade)
  {
    switch (action)
    {
      case SKIN_ACTION_SHADE:    return SKIN_CURSOR_SHADE_SHADE;
      case SKIN_ACTION_MINIMIZE: return SKIN_CURSOR_SHADE_MINIMIZE;
      case SKIN_ACTION_POSITION: return SKIN_CURSOR_SHADE_POSITION;
      case SKIN_ACTION_CLOSE:    return SKIN_CURSOR_SHADE_CLOSE;
      case SKIN_ACTION_MENU:     return SKIN_CURSOR_SHADE_MENU;
    	default:
    		break;
    }

    return SKIN_CURSOR_SHADE_DEFAULT;
  }

  switch (action)
  {
    case SKIN_ACTION_VOLUME:
    case SKIN_ACTION_BALANCE: return SKIN_CURSOR_VOLUME;
    case SKIN_ACTION_POSITION: return SKIN_CURSOR_POSITION;
    case SKIN_ACTION_SHADE:    return SKIN_CURSOR_SHADE;
    case SKIN_ACTION_MINIMIZE: return SKIN_CURSOR_MINIMIZE;
    case SKIN_ACTION_CLOSE:    return SKIN_CURSOR_CLOSE;
    case SKIN_ACTION_MENU:     return SKIN_CURSOR_MENU;
  	default:
  		break;
  }

  /* the name of the song is taken with the mouse */
  if (x >= 105 && x <= 266 && y >= 24 && y <= 35)
    return SKIN_CURSOR_SONGNAME;

  /* the title of the window drags it */
  if (y < 14)
    return SKIN_CURSOR_TITLE;

  return SKIN_CURSOR_DEFAULT;
}

/*
  The size of the window on the screen.  A window that is twice the size
  is twice as big.
*/
int SkinWindow::getWidth() const
{
  return SKIN_WINDOW_WIDTH * (isDoubleSize() ? 2 : 1);
}

int SkinWindow::getHeight() const
{
  int height = skin.isShaded() ? SKIN_WINDOW_SHADE_HEIGHT : SKIN_WINDOW_HEIGHT;
  return height * (isDoubleSize() ? 2 : 1);
}

/*
  The window of the player is made twice the size.
*/
void SkinWindow::setDoubleSize(bool doubleSize)
{
  doubleSize = doubleSize ? 1 : 0;
  if (skin.getState()->doubleSize == doubleSize)
    return;

  int oldHeight = getHeight();

  /* the place of the window before it is made another size */
  RECT oldRect;
  Wasabi::Std::Wnd::getWindowRect(hwnd, &oldRect);

  skin.getState()->doubleSize = doubleSize;

  /*
    The window of the equalizer is twice the size when the option of the
    client of windows says that it is.
  */
  if (eqdsize)
    equalizerWindow.setDoubleSize(doubleSize);

  /* the buffer the window is drawn into is made again in the new size */
  if (buffer)
  {
    SkinDeleteDC(buffer);
    buffer = SkinCreateDCForContext(nullptr, getWidth(), getHeight());
  }

  if (!hwnd)
    return;

  RECT window;
  Wasabi::Std::Wnd::getWindowRect(hwnd, &window);

  Wasabi::Std::Wnd::setWndPos(hwnd, nullptr, window.left, window.top,
                              getWidth(), getHeight(),
                              1 /* no z order */, 1 /* no activate */,
                              0, 0 /* move */, 0 /* resize */);

  /*
    The windows of the player that are put against the bottom of this
    one are put against it again, for it is another size now.
  */
  moveDockedWindows(hwnd, oldRect, 0, getHeight() - oldHeight);

  /* the shape of the window is made again, for it is twice as big */
  applyRegion();

  skin.refresh();
  Wasabi::Std::Wnd::invalidateRect(hwnd, nullptr);
}

/*
  The window of the equalizer is opened.  It comes under the window of
  the player.
*/
void SkinWindow::openEqualizer()
{
  if (equalizerOpen)
    return;

  if (!equalizerWindow.hwnd)
  {
    /* the bands of the equalizer are the ones of the standard */
    equalizerWindow.setIsoFrequencies(skin.getState()->eqFrequencies != 0);

    if (!equalizerWindow.load(skinDirectory, builtinDirectory))
      return;

    /*
      The place and the size of the window of the equalizer are the ones
      they were when the player was closed.
    */
    int ew = savedEqualizerWidth > 0 ? savedEqualizerWidth : EQUALIZER_WINDOW_WIDTH;
    int eh = savedEqualizerHeight > 0 ? savedEqualizerHeight : EQUALIZER_WINDOW_HEIGHT;

    if (!equalizerWindow.create(ew, eh, L"Winamp Equalizer"))
      return;

    equalizerWindow.setEqualizer(playback ? playback->getEqualizer() : nullptr);
    equalizerWindow.setPlayback(playback);
    equalizerWindow.setMainWindow(this);
    equalizerWindow.setPresets(equalizerPresets);
    equalizerWindow.setOnClose(OnEqualizerClosed, this);
    equalizerWindow.setOnSnap(OnWindowSnap, this);
    equalizerWindow.setOnSizeChanged(OnWindowSizeChanged, this);
    equalizerWindow.setTooltips(skin.getState()->tooltips != 0);
    equalizerWindow.setCursors(skin.getState()->skinnedCursors != 0);
    equalizerWindow.setOnEqValue(OnEqValue, this);

    /* the window of the equalizer is twice the size when the option of
       the client of windows says that it is */
    if (eqdsize)
      equalizerWindow.setDoubleSize(isDoubleSize());

    if (savedEqualizerX >= 0 && savedEqualizerY >= 0)
      equalizerWindow.setPosition(savedEqualizerX, savedEqualizerY);

    if (savedEqualizerShaded)
      equalizerWindow.toggleShade();
  }

  /*
    The window of the equalizer is always in front of the other
    windows when the option of it is on.
  */
  equalizerWindow.setAlwaysOnTop(alwaysOnTop);

  equalizerOpen = true;
  equalizerWindow.setVisible(true);

  positionWindows();

  /* the button of the equalizer stays down */
  skin.getState()->eqOpen = 1;
  skin.refresh();
}

/*
  The window of the equalizer is closed.
*/
void SkinWindow::closeEqualizer()
{
  if (!equalizerOpen)
    return;

  equalizerOpen = false;
  equalizerWindow.setVisible(false);

  skin.getState()->eqOpen = 0;
  skin.refresh();
}

/*
  The window of the playlist is opened.
*/
void SkinWindow::openPlaylist()
{
  if (playlistOpen)
    return;

  if (!playlistWindow.hwnd)
  {
    /*
      The place and the size of the window of the list of the songs are
      the ones they were when the player was closed.
    */
    int pw = savedPlaylistWidth > 0 ? savedPlaylistWidth : PLAYLIST_WINDOW_WIDTH;
    int ph = savedPlaylistHeight > 0 ? savedPlaylistHeight : PLAYLIST_WINDOW_HEIGHT;

    if (!playlistWindow.load(skinDirectory, builtinDirectory))
      return;

    /* the files that are dropped on the window of the list of the songs
       go into the list. */
    if (!playlistWindow.create(pw, ph, L"Winamp Playlist", true))
      return;

    playlistWindow.setPlaylist(playback ? playback->getPlaylist() : nullptr);
    playlistWindow.setPlayback(playback);
    playlistWindow.setRenderer(&skin);
    playlistWindow.setOnClose(OnPlaylistClosed, this);
    playlistWindow.setOnAddFiles(OnAddFiles, this);
    playlistWindow.setOnAddFolder(OnAddFolder, this);
    playlistWindow.setOnAddURL(OnAddURL, this);
    playlistWindow.setOnAction(OnPlaylistAction, this);
    playlistWindow.setOldSchoolButtons(oldSchoolPlaylistButtons);
    playlistWindow.setOnSnap(OnWindowSnap, this);
    playlistWindow.setOnSizeChanged(OnWindowSizeChanged, this);
    playlistWindow.setTooltips(skin.getState()->tooltips != 0);
    playlistWindow.setCursors(skin.getState()->skinnedCursors != 0);

    if (savedPlaylistX >= 0 && savedPlaylistY >= 0)
      playlistWindow.setPosition(savedPlaylistX, savedPlaylistY);

    if (savedPlaylistShaded)
      playlistWindow.toggleShade();
  }

  /*
    The window of the list of the songs is always in front of the
    other windows when the option of it is on.
  */
  playlistWindow.setAlwaysOnTop(alwaysOnTop);

  playlistOpen = true;
  playlistWindow.setVisible(true);
  playlistWindow.songsChanged();

  /*
    The list is brought to the song that plays when the window is opened,
    the same way the client of windows brings it.
  */
  if (playback)
    playlistWindow.scrollToSong(playback->getPlaylist()->getCurrent());

  positionWindows();

  /* the button of the playlist stays down */
  skin.getState()->plOpen = 1;
  skin.refresh();
}

/*
  The window of the playlist is closed.
*/
void SkinWindow::closePlaylist()
{
  if (!playlistOpen)
    return;

  playlistOpen = false;
  playlistWindow.setVisible(false);

  skin.getState()->plOpen = 0;
  skin.refresh();
}

/*
  The windows of the player are put under the window of the player: the
  playlist comes under the equalizer when it is open.  A window that is
  rolled up into a bar is as high as a bar, so the window that comes
  under it comes closer to it.
*/
void SkinWindow::positionWindows()
{
  RECT main;
  Wasabi::Std::Wnd::getWindowRect(hwnd, &main);

  int x = main.left;
  int y = main.bottom;

  if (equalizerOpen)
  {
    equalizerWindow.setPosition(x, y);
    y += equalizerWindow.getHeight();
  }

  if (playlistOpen)
    playlistWindow.setPosition(x, y);

}

/*
  Asks the user for the songs to play.  The panel of the system is
  shown, and the names of the songs that are chosen come back.
*/
bool SkinWindow::askForFiles(std::vector<std::wstring> &names)
{
  NSOpenPanel *panel = [NSOpenPanel openPanel];
  [panel setCanChooseFiles:YES];
  [panel setCanChooseDirectories:NO];
  [panel setAllowsMultipleSelection:YES];
  [panel setMessage:@"Choose the songs that come in the list"];

  if ([panel runModal] != NSModalResponseOK)
    return false;

  for (NSURL *url in panel.URLs)
  {
    const char *path = url.fileSystemRepresentation;
    if (!path || !path[0])
      continue;

    names.push_back(WideFromUtf8(path));
  }

  return !names.empty();
}

/*
  Asks the user for a folder of songs.  The names of the songs in it
  come back.
*/
bool SkinWindow::askForFolder(std::vector<std::wstring> &names)
{
  NSOpenPanel *panel = [NSOpenPanel openPanel];
  [panel setCanChooseFiles:NO];
  [panel setCanChooseDirectories:YES];
  [panel setAllowsMultipleSelection:NO];
  [panel setMessage:@"Choose the folder of the songs"];

  if ([panel runModal] != NSModalResponseOK)
    return false;

  for (NSURL *url in panel.URLs)
  {
    const char *path = url.fileSystemRepresentation;
    if (!path || !path[0])
      continue;

    names.push_back(WideFromUtf8(path));
  }

  return !names.empty();
}

/*
  Asks the user for the place of a song on the network.  The place that
  is given comes back.
*/
bool SkinWindow::askForUrl(std::wstring &url)
{
  NSAlert *alert = [[NSAlert alloc] init];
  [alert setMessageText:@"Open Location"];
  [alert addButtonWithTitle:@"OK"];
  [alert addButtonWithTitle:@"Cancel"];

  NSTextField *field = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 360, 24)];
  [[alert window] setInitialFirstResponder:field];

  [alert setAccessoryView:field];

  if ([alert runModal] != NSAlertFirstButtonReturn)
    return false;

  NSString *text = [field stringValue];
  if (!text || !text.length)
    return false;

  const char *bytes = text.UTF8String;
  if (!bytes)
    return false;

  url = WideFromUtf8(bytes);

  return !url.empty();
}

/*
  A place on the network is put in the list of the songs and plays, the
  same way the client of windows does it.  When the list of the songs is
  emptied first, the place takes the place of the songs of it.
*/
void SkinWindow::chooseUrl(bool clearList)
{
  std::wstring url;
  if (!askForUrl(url) || !playback)
    return;

  Playlist *list = playback->getPlaylist();

  if (clearList)
  {
    /* the songs of the list go away before the place comes */
    list->clear();
  }

  list->addFile(url.c_str());

  playlistWindow.songsChanged();

  /* the place plays when the list of the songs is emptied first */
  if (clearList)
    playback->playFile(0);
}

void SkinWindow::openUrl()
{
  chooseUrl(true);
}

/*
  The place on the network is added to the songs of the list, the way
  the menu of the list of the songs does it.
*/
void SkinWindow::addUrlToPlaylist()
{
  chooseUrl(false);
}

/*
  The songs of the player are chosen with a panel of the system, and they
  are put in the list of the player.  When they are to be played, the
  first of them starts.  When the list of the songs is emptied
  first, the songs that are chosen take the place of the songs of it.
*/
void SkinWindow::chooseFiles(bool clearList, bool playFiles)
{
  std::vector<std::wstring> names;
  if (!askForFiles(names))
    return;

  if (names.empty() || !playback)
    return;

  std::vector<const wchar_t *> paths;
  paths.reserve(names.size());
  for (size_t i = 0; i < names.size(); i++)
    paths.push_back(names[i].c_str());

  if (clearList)
  {
    /* the songs of the list go away before the new ones come */
    playback->getPlaylist()->clear();
  }

  /* the place of the first of the songs that come in the list */
  int first = playback->getFileCount();

  playback->addFiles(&paths[0], (int)paths.size());
  playlistWindow.songsChanged();

  if (playFiles && playback->getFileCount() > first)
    playback->playFile(first);
}

/*
  The files of the player take the place of the songs of the list and
  they play.
*/
void SkinWindow::openFiles()
{
  chooseFiles(true, true);
}

/*
  The files of the player are added to the songs of the list, the same
  way the menu of the list of the songs does it.
*/
void SkinWindow::addFilesToPlaylist()
{
  chooseFiles(false, false);
}

/*
  The list of the songs is read out of a file.
*/
void SkinWindow::openPlaylistFile()
{
  NSOpenPanel *panel = [NSOpenPanel openPanel];
  [panel setCanChooseFiles:YES];
  [panel setCanChooseDirectories:NO];
  [panel setAllowsMultipleSelection:NO];
  [panel setMessage:@"Choose the list of the songs"];

  if ([panel runModal] != NSModalResponseOK)
    return;

  NSURL *url = [panel URL];
  if (!url)
    return;

  const char *path = url.fileSystemRepresentation;
  if (!path || !path[0])
    return;

  playlistWindow.loadFromFile(WideFromUtf8(path).c_str());
}

/*
  The list of the songs is written in a file.
*/
void SkinWindow::savePlaylistFile()
{
  NSSavePanel *panel = [NSSavePanel savePanel];
  [panel setMessage:@"Save the list of the songs"];
  [panel setNameFieldStringValue:@"playlist.m3u"];

  if ([panel runModal] != NSModalResponseOK)
    return;

  NSURL *url = [panel URL];
  if (!url)
    return;

  const char *path = url.fileSystemRepresentation;
  if (!path || !path[0])
    return;

  playlistWindow.saveToFile(WideFromUtf8(path).c_str());
}

/*
  The songs of a folder are put in the list of the player.
*/
void SkinWindow::chooseFolder(bool clearList)
{
  std::vector<std::wstring> folders;
  if (!askForFolder(folders))
    return;

  if (folders.empty() || !playback)
    return;

  /* the songs that are in the folder */
  std::vector<std::wstring> names;

  for (size_t i = 0; i < folders.size(); i++)
  {
    NSString *folder = [NSString stringWithUTF8String:Utf8FromWide(folders[i]).c_str()];
    if (!folder)
      continue;

    NSArray<NSString *> *entries = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:folder
                                                                                       error:nil];
    if (!entries)
      continue;

    for (NSString *entry in entries)
    {
      NSString *full = [folder stringByAppendingPathComponent:entry];

      NSDictionary *attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:full
                                                                                  error:nil];
      if (!attributes || [attributes fileType] == NSFileTypeDirectory)
        continue;

      const char *song = [full fileSystemRepresentation];
      if (!song || !song[0])
        continue;

      names.push_back(WideFromUtf8(song));
    }
  }

  if (names.empty())
    return;

  std::vector<const wchar_t *> paths;
  paths.reserve(names.size());
  for (size_t i = 0; i < names.size(); i++)
    paths.push_back(names[i].c_str());

  if (clearList)
  {
    /* the songs of the list go away before the songs of the folder come */
    playback->getPlaylist()->clear();
  }

  playback->addFiles(&paths[0], (int)paths.size());
  playlistWindow.songsChanged();
}

/*
  The songs of the folder take the place of the songs of the list, the
  same way the button of the files of the client of windows does it with
  the shift key held down.  Nothing plays, the same way there too.
*/
void SkinWindow::openFolder()
{
  chooseFolder(true);
}

/*
  The songs of the folder are added to the songs of the list, the same
  way the menu of the list of the songs does it.
*/
void SkinWindow::addFolderToPlaylist()
{
  chooseFolder(false);
}

/*
  The name of the song says where the song goes while the bar of the
  place is dragged.
*/
void SkinWindow::showSeekTarget()
{
  if (!playback)
    return;

  int length = playback->getLength();
  if (length <= 0)
    return;

  int position = skin.getState()->position;
  int time = (position * length) / 256;

  wchar_t text[128];
  swprintf(text, sizeof(text) / sizeof(text[0]),
           L"Seek to: %02d:%02d/%02d:%02d (%d%%)",
           time / 60000, (time / 1000) % 60,
           length / 60000, (length / 1000) % 60,
           (time * 100) / length);

  wchar_t *title = skin.getState()->songTitle;
  int at = 0;

  while (text[at] && at < 127)
  {
    title[at] = text[at];
    at++;
  }
  title[at] = 0;
}

/*
  The analyser of the window is drawn again.  The sound is taken apart
  here, in the thread that draws the window.
*/
void SkinWindow::updateSpectrum()
{
  if (!playback)
    return;

  /* the sound of the last moment is taken apart */
  playback->updateSpectrum();

  const int *bands = playback->getSpectrum();
  for (int i = 0; i < SPECTRUM_BANDS; i++)
    skin.getState()->spectrum[i] = bands[i];

  /*
    A plugin of the visualiser draws the sound of the song in a window of
    its own.
  */
  if (skin.getState()->visPlugin)
  {
    playback->renderVisPlugin();

    Wasabi::Std::Wnd::invalidateRect(hwnd, nullptr);
    return;
  }

  /* only the analyser of the window is drawn again */
  skin.drawAnalyser();

  Wasabi::Std::Wnd::invalidateRect(hwnd, nullptr);
}

/*
  The window that is moved is put against the other windows of the
  player.  The one that is called for the windows of the player does
  the work of it.
*/
static void OnWindowSnap(void *context, HWND moving, int *x, int *y, int width, int height, bool shift)
{
  if (!context)
    return;

  ((SkinWindow *)context)->snapWindow(moving, x, y, width, height, shift);
}

/*
  A window of the player has changed its size.  The windows that are put
  against the bottom of it are put against it again.
*/
static void OnWindowSizeChanged(void *context, HWND window, int difference)
{
  if (!context)
    return;

  /* the place of the window before it changed its size */
  RECT oldRect;
  Wasabi::Std::Wnd::getWindowRect(window, &oldRect);

  ((SkinWindow *)context)->moveDockedWindows(window, oldRect, 0, difference);
}

/*
  The window that is moved is put against the other windows of the
  player, when they are near
  each other.  The key of the shift turns the switch of it around.  The
  windows of the player that are put against the bottom of the window
  that is moved come along with it, the same way the client of windows
  moves them.
*/
void SkinWindow::snapWindow(HWND moving, int *x, int *y, int width, int height, bool shift)
{
  SkinState *state = skin.getState();

  RECT old;
  Wasabi::Std::Wnd::getWindowRect(moving, &old);

  /* the key of the shift turns the switch of the putting together around */
  bool snap = (state->snap != 0) != shift;

  if (snap)
  {
    int distance = state->snapLength;
    if (distance < 0)
      distance = 0;

    RECT source = {*x, *y, *x + width, *y + height};

    /* the windows of the player that the window is put against */
    HWND others[3] = {(HWND)hwnd, equalizerWindow.hwnd, playlistWindow.hwnd};

    for (int i = 0; i < 3; i++)
    {
      if (!others[i] || others[i] == moving)
        continue;

      RECT dest;
      Wasabi::Std::Wnd::getWindowRect(others[i], &dest);

      snapRectToRect(&source, dest, distance);
    }

    *x = source.left;
    *y = source.top;
  }

  /*
    The windows of the player that are put against the bottom of the
    window that is moved come along with it.  They are moved after the
    place of the window is put against the other windows, for the
    windows that are put against it have to stay against the place it
    ends up in.
  */
  moveDockedWindows(moving, old, *x - old.left, *y - old.top);
}

/*
  The windows that are put against the bottom of a window come along
  with it.  The places of the windows are the ones they had before any
  of them was moved, and a window is moved once: a window that is moved
  while the others are looked for would be found again under the place
  it had, and the windows would be moved for ever.
*/
static void moveDockedWindowsOf(SkinPanelWindow *const *panels, const RECT *before, int count,
                                HWND moved, const RECT &oldRect, int differenceX, int differenceY,
                                bool *done)
{
  for (int i = 0; i < count; i++)
  {
    if (done[i] || !panels[i]->hwnd || panels[i]->hwnd == moved)
      continue;

    /*
      The window is put against the bottom of the other one when the top
      of it is the bottom of the other one and they are side by side,
      the same way the client of windows puts them there.
    */
    if (before[i].top != oldRect.bottom)
      continue;
    if (before[i].right <= oldRect.left || before[i].left >= oldRect.right)
      continue;

    done[i] = true;
    panels[i]->setPosition(before[i].left + differenceX, before[i].top + differenceY);

    /* the windows that are put against it come along */
    moveDockedWindowsOf(panels, before, count, panels[i]->hwnd, before[i], differenceX, differenceY, done);
  }
}

/*
  The windows of the player that are put against the bottom of a window
  are put against it again when it moves or when it changes its size, the
  same way the client of windows does it.
*/
void SkinWindow::moveDockedWindows(HWND moved, const RECT &oldRect, int differenceX, int differenceY)
{
  if (!moved || (!differenceX && !differenceY))
    return;

  SkinPanelWindow *panels[2] = {&equalizerWindow, &playlistWindow};
  RECT before[2];
  bool done[2] = {false, false};

  for (int i = 0; i < 2; i++)
  {
    before[i].left = before[i].top = before[i].right = before[i].bottom = 0;
    if (panels[i]->hwnd)
      Wasabi::Std::Wnd::getWindowRect(panels[i]->hwnd, &before[i]);
  }

  moveDockedWindowsOf(panels, before, 2, moved, oldRect, differenceX, differenceY, done);
}

/*
  The place of a window is put against the place of another one, the same
  way the client of windows puts it there.
*/
void SkinWindow::snapRectToRect(RECT *source, const RECT &dest, int distance)
{
#define INREG(x, l, h) ((x) >= (l) && (x) <= (h))
#define IRR(l1, r1, l2, r2) (INREG(l1, l2, r2) || INREG(r1, l2, r2) || INREG(l2, l1, r1) || INREG(r2, l1, r1))
#define CLOSETO(x, t) INREG(x, (t) - distance, (t) + distance)

  if (IRR(dest.left, dest.right, source->left, source->right))
  {
    if (CLOSETO(source->top, dest.bottom))
    {
      source->bottom += dest.bottom - source->top;
      source->top = dest.bottom;
    }
    else if (CLOSETO(source->bottom, dest.top))
    {
      source->top = dest.top - (source->bottom - source->top);
      source->bottom = dest.top;
    }
  }

  if (IRR(dest.top, dest.bottom, source->top, source->bottom))
  {
    if (CLOSETO(source->right, dest.left))
    {
      source->left = dest.left - (source->right - source->left);
      source->right = dest.left;
    }
    else if (CLOSETO(source->left, dest.right))
    {
      /* the window keeps its size when it is put against the other one */
      source->right += dest.right - source->left;
      source->left = dest.right;
    }
  }

  if (source->right == dest.left || source->left == dest.right)
  {
    if (CLOSETO(source->top, dest.top))
    {
      source->bottom += dest.top - source->top;
      source->top = dest.top;
    }
    else if (CLOSETO(source->bottom, dest.bottom))
    {
      source->top += dest.bottom - source->bottom;
      source->bottom = dest.bottom;
    }
  }

  if (source->bottom == dest.top || source->top == dest.bottom)
  {
    if (CLOSETO(source->left, dest.left))
    {
      source->right += dest.left - source->left;
      source->left = dest.left;
    }
    else if (CLOSETO(source->right, dest.right))
    {
      source->left += dest.right - source->right;
      source->right = dest.right;
    }
  }

#undef INREG
#undef IRR
#undef CLOSETO
}

/*
  The way the analyser shows the sound is changed.
*/
void SkinWindow::setAnalyserMode(int mode)
{
  if (mode < 0)
    mode = 0;
  if (mode > 2)
    mode = 2;

  skin.getState()->analyserMode = mode;

  skin.drawAnalyser();
  Wasabi::Std::Wnd::invalidateRect(hwnd, nullptr);
}

/*
  The window is drawn again and the name of the song scrolls a little.
  The player calls it while the song is playing.
*/
void SkinWindow::tick()
{
  /*
    The sound goes down a little further when it is going down, the same
    way the client of windows does it.
  */
  if (playback && playback->fadeDown())
  {
    /* the bar of the volume shows the sound that is going down */
    skin.getState()->volume = playback->getVolume();
  }

  skin.advanceSongScroll();
  refresh();
}

/*
  Puts the state of the player into the skin and draws the window again.
  The player calls it while the song is playing.
*/
/*
  The name of the window says what the player is playing, when the option of it is on.
*/
void SkinWindow::updateCaption()
{
  if (!hwnd)
    return;

  SkinState *state = skin.getState();

  /* the name of the song, or the error of it */
  std::wstring title;
  if (state->errorText[0])
    title = state->errorText;
  else if (state->songTitle[0])
    title = state->songTitle;

  std::wstring text;

  if (!title.empty())
  {
    /* the place of the song in the list of the songs is said with it */
    if (state->showSongNumber && state->songNumber > 0)
    {
      wchar_t number[32];
      swprintf(number, sizeof(number) / sizeof(number[0]), L"%d. ", state->songNumber);
      text += number;
    }

    text += title;
    text += L" - Winamp";
  }
  else
  {
    text += L"Winamp";
  }

  /* what the player is doing is said at the end of it */
  if (state->playState == 2)
    text += L" [Stopped]";
  else if (state->playState == 4)
    text += L" [Paused]";

  /* the name of the window is only said when it is another one */
  if (text == caption)
    return;

  caption = text;
  Wasabi::Std::Wnd::setWndName(hwnd, caption.c_str());
}

/*
  The window of the player comes to the front.
*/
void SkinWindow::bringToFront()
{
  if (!hwnd)
    return;

  NSWindow *window = (__bridge NSWindow *)hwnd;
  if (!window)
    return;

  Wasabi::Std::Wnd::activateApp();
  [window makeKeyAndOrderFront:nil];
}

void SkinWindow::refresh()
{
  if (!playback)
    return;

  SkinState *state = skin.getState();

  /* the name of the song */
  if (!skin.isDraggingPosition())
  {
    /*
      The value of a band of the sound is shown in the place of the name
      of the song while the mouse is on the band.
    */
    if (state->eqValue[0])
      wcsncpy(state->songTitle, state->eqValue,
              (int)sizeof(state->songTitle) / sizeof(*state->songTitle) - 1);
    else
      playback->getSongName(state->songTitle, (int)sizeof(state->songTitle) / sizeof(*state->songTitle));

    /*
      The error of a song that cannot be played is shown in the place of
      the name of the song.
    */
    /*
      The place of the song in the list of the songs is kept, for the
      name of the song can show it.
    */
    {
      Playlist *list = playback->getPlaylist();
      int current = list ? list->getCurrent() : -1;
      state->songNumber = current >= 0 ? current + 1 : 0;
    }

    const wchar_t *error = playback->getError();
    wcsncpy(state->errorText, error ? error : L"",
            (int)sizeof(state->errorText) / sizeof(*state->errorText) - 1);
    state->errorText[(int)sizeof(state->errorText) / sizeof(*state->errorText) - 1] = 0;

    /* the name of the window says what the player is playing */
    updateCaption();
  }

  /* the time of the song */
  int length = playback->getLength();
  int time = playback->getTime();
  if (time < 0) time = 0;
  if (length > 0 && time > length) time = length;

  /*
    The window shows the time that is gone, or the time that is left.
  */
  if (state->timeLeftMode && length > 0)
  {
    int left = length - time;
    if (left < 0) left = 0;
    time = left;
  }

  state->minutes = time / 60000;
  state->seconds = (time / 1000) % 60;

  /*
    The length of the song is written with the name of it.
  */
  state->songLength = (length > 0) ? (length / 1000) : -1;

  /* the place in the song */
  if (!skin.isDraggingPosition())
    state->position = playback->getPosition();

  /* the bands of the sound, for the analyser of the window */
  {
    const int *bands = playback->getSpectrum();
    for (int i = 0; i < SPECTRUM_BANDS; i++)
      state->spectrum[i] = bands[i];

    /* the shape of the sound, for the oscilloscope of the window */
    const int *wave = playback->getWaveform();
    for (int i = 0; i < SPECTRUM_BANDS; i++)
      state->waveform[i] = wave[i];
  }

  /* what the player is doing */
  /*
    The icon that shows what the player is doing: the song plays, it is
    paused, or it is stopped.  The client of windows shows the icon of
    the stop when the player is not playing.
  */
  if (playback->isPlaying()) state->playState = 1;
  else if (playback->isPaused()) state->playState = 4;
  else state->playState = 2;

  /* the sound of the song */
  int bitrate = playback->getBitrate();
  if (bitrate > 0)
    state->bitrate = bitrate;

  /*
    The sign that shows if the song is in mono or in stereo, the same
    way the client of windows shows it.
  */
  state->monoStereo = playback->getChannels();

  /*
    The songs play in a random order, and the list begins again when it
    is over.
  */
  playback->setShuffle(state->shuffle != 0);
  playback->setRepeat(state->repeat != 0);
  playback->setManualAdvance(state->manualAdvance != 0);
  playback->setRecycleBin(state->recycleBin != 0);
  playback->setShowNumbers(state->showNumbersInPlaylist != 0);
  playback->setZeroPadNumbers(state->zeroPadNumbers != 0);

  /* the skin shows the sample rate in kilohertz, the same as the client */
  int mixrate = playback->getSampleRate();
  if (mixrate > 0)
    state->mixrate = mixrate / 1000;

  /* the skin is drawn again with the state of the player */
  skin.refresh();

  Wasabi::Std::Wnd::invalidateRect(hwnd, nullptr);

  /* the list of the songs shows the song that plays */
  if (playlistOpen)
    playlistWindow.refresh();

  /* the window of the equalizer has the sound of the player on it */
  if (equalizerOpen)
  {
    equalizerWindow.setSound(state->volume, state->balance);
    equalizerWindow.refresh();
  }
}

LRESULT SkinWindow::wndProc(HWND hWnd, UINT uMsg, WPARAM wParam, LPARAM lParam)
{
  switch (uMsg)
  {
    case WM_DROPFILES:
    {
      /*
        The files that were dropped on the window take the place of the
        songs of the list, and they start to play.  The shift key is
        held down, the files are added to the list and nothing plays.
      */
      HDROP drop = reinterpret_cast<HDROP>(wParam);
      int count = Wasabi::Std::Wnd::getDroppedFileCount(drop);

      if (count > 0)
      {
        std::vector<std::wstring> names;
        for (int i = 0; i < count; i++)
        {
          wchar_t buffer[1024];
          if (Wasabi::Std::Wnd::getDroppedFile(drop, i, buffer, 1024) <= 0)
            continue;

          names.push_back(buffer);
        }

        handleDroppedFiles(names, Wasabi::Std::Wnd::getDroppedFileModifiers(drop));
      }

      Wasabi::Std::Wnd::freeDroppedFiles(drop);
      break;
    }

    case WM_ACTIVATE:
    {
      /*
        The window of the player comes to the front or it goes back.
        The bar of its title is drawn in another way then.
      */
      skin.getState()->active = wParam ? 1 : 0;
      skin.refresh();
      break;
    }

    case WM_PAINT:
    {
      /* the drawing context of the window server is handed over */
      CGContextRef context = reinterpret_cast<CGContextRef>(wParam);
      if (!context || !buffer)
        break;

      /* the skin is drawn at the size of the client of windows */
      skin.paint(skin.getBuffer());

      /*
        and the buffer is put on the display, twice the size when the
        window of the player is twice the size
      */
      if (isDoubleSize())
      {
        SkinStretchBlt(buffer, 0, 0, getWidth(), getHeight(),
                       skin.getBuffer(), 0, 0, SKIN_WINDOW_WIDTH, SKIN_WINDOW_HEIGHT,
                       SRCCOPY);
      }
      else
      {
        SkinBitBlt(buffer, 0, 0, SKIN_WINDOW_WIDTH, SKIN_WINDOW_HEIGHT,
                   skin.getBuffer(), 0, 0, SRCCOPY);
      }

      SkinPresent(buffer, context);
      break;
    }

    case WM_MOUSEWHEEL:
    {
      /*
        The wheel of the mouse makes the sound of the player louder or
        quieter.
      */
      int notches = (((short)HIWORD(wParam)) / WHEEL_DELTA);
      if (!notches || !playback)
        break;

      /*
        The wheel of the mouse does not make the sound of the player
        louder when the switch of it is on.
      */
      if (skin.getState()->noMouseWheel)
        break;

      int volume = playback->getVolume() + notches * 4;
      if (volume > 255) volume = 255;
      if (volume < 0) volume = 0;

      playback->setVolume(volume);
      skin.getState()->volume = volume;
      skin.refresh();
      break;
    }

    case WM_RBUTTONDOWN:
    {
      /*
        The right button of the mouse opens the menu that belongs to the
        place of the window that it is on.
      */
      int x, y;
      mousePosition(lParam, &x, &y);

      showRightMenu(x, y);
      break;
    }

    case WM_LBUTTONDOWN:
    {
      /*
        A double click on the name of the song opens the information of
        it.
      */
      int x, y;
      mousePosition(lParam, &x, &y);

      /*
        The keys of the keyboard that are held down come with the message
        of the mouse.
      */
      modifierFlags = (int)(wParam & (MK_SHIFT | MK_CONTROL | MK_ALT));

      int action = skin.hitTest(x, y);

      if (action == SKIN_ACTION_CLOSE)
      {
        /*
          The close button with the shift key held down hides the window
          and the player keeps playing.
        */
        if (modifierFlags & MK_SHIFT)
        {
          setHidden(true);
          break;
        }

        [NSApp terminate:nil];
        break;
      }

      if (action == SKIN_ACTION_MINIMIZE)
      {
        /* the window becomes a small one in the dock */
        NSWindow *window = (__bridge NSWindow *)hWnd;
        [window miniaturize:nil];
        break;
      }

      if (action == SKIN_ACTION_SHADE)
      {
        /* the window rolls up into a bar */
        toggleShade();
        break;
      }

      if (action == SKIN_ACTION_MENU)
      {
        /* the menu of the player opens under the button */
        showMenu(x, y);
        break;
      }

      if (action == SKIN_ACTION_ABOUT)
      {
        /*
          The window that says what this player is opens.
        */
        doAction(ACTION_ABOUT);
        break;
      }

      if (action == SKIN_ACTION_TIME)
      {
        /*
          The time of the song is the time that is gone, and a click on it
          makes it the time that is left.
        */
        setTimeLeftMode(!isTimeLeftMode());
        break;
      }

      if (action == SKIN_ACTION_DRAG)
      {
        /* the title bar drags the window */
        draggingWindow = true;

        POINT mouse;
        Wasabi::Std::getMousePos(&mouse);
        dragMouseX = mouse.x;
        dragMouseY = mouse.y;

        RECT window;
        Wasabi::Std::Wnd::getWindowRect(hWnd, &window);
        dragWindowX = window.left;
        dragWindowY = window.top;
        break;
      }

      /* the rest of the window is given to the skin */
      pressedButton = action;
      mouseDown = true;
      skin.mouseEvent(x, y, 1, MK_LBUTTON | modifierFlags);

      /* the name of the song says where the song goes */
      if (action == SKIN_ACTION_POSITION)
        showSeekTarget();

      /* the bars of the volume and of the balance are the sound of the player */
      if (playback)
      {
        playback->setVolume(skin.getState()->volume);
        playback->setBalance(skin.getState()->balance);
      }

      Wasabi::Std::Wnd::invalidateRect(hWnd, nullptr);
      break;
    }

    case WM_SETCURSOR:
    {
      /*
        The system is asking for the shape of the pointer of the mouse
        over the window.  The place of the mouse is the one that is
        given, so that the shape of the pointer is the one of the thing
        that is under it.
      */
      int x, y;
      mousePosition(lParam, &x, &y);

      if (skin.getState()->skinnedCursors)
        SkinCursorSet(hWnd, cursorSlot(x, y));
      else
        Wasabi::Std::Wnd::setSystemCursor((OSWINDOWHANDLE)hWnd, IDC_ARROW);

      return TRUE;
    }

    case WM_MOUSEMOVE:
    {
      int x, y;
      mousePosition(lParam, &x, &y);

      if (draggingWindow)
      {
        /* the window follows the mouse */
        POINT mouse;
        Wasabi::Std::getMousePos(&mouse);

        RECT window;
        Wasabi::Std::Wnd::getWindowRect(hWnd, &window);

        int x2 = dragWindowX + (mouse.x - dragMouseX);
        int y2 = dragWindowY + (mouse.y - dragMouseY);

        /*
          The window is put against the other windows of the player, the
          same way the client of windows puts it there.
        */
        {
          bool shift = (wParam & MK_SHIFT) != 0;
          snapWindow(hWnd, &x2, &y2, window.right - window.left,
                     window.bottom - window.top, shift);
        }

        Wasabi::Std::Wnd::setWndPos(hWnd, nullptr, x2, y2,
                                    window.right - window.left,
                                    window.bottom - window.top,
                                    1 /* no z order */, 1 /* no activate */,
                                    0, 0 /* move */, 1 /* no resize */);

        break;
      }

      skin.mouseEvent(x, y, 0, mouseDown ? MK_LBUTTON : 0);

      /*
        The tip of the thing that is under the mouse of the user is
        shown.
      */
      {
        int action = skin.hitTest(x, y);
        const wchar_t *text = SkinTooltipForAction(action, x, y);

        POINT mouse;
        Wasabi::Std::getMousePos(&mouse);

        tooltip.setEnabled(skin.getState()->tooltips != 0);
        tooltip.setText(text, mouse.x, mouse.y);
      }

      /* the name of the song says where the song goes */
      if (skin.isDraggingPosition())
        showSeekTarget();

      /* the bars of the volume and of the balance are the sound of the player */
      if (playback)
      {
        playback->setVolume(skin.getState()->volume);
        playback->setBalance(skin.getState()->balance);
      }

      Wasabi::Std::Wnd::invalidateRect(hWnd, nullptr);
      break;
    }

    case WM_MOUSELEAVE:
    {
      /* the tip of the thing under the mouse goes away with it */
      tooltip.clear();
      break;
    }

    case WM_LBUTTONDBLCLK:
    {
      /*
        A double click on the name of the song opens the information of
        it, a double click on the sound of the player changes the way it
        is shown, a double click on the time of the song changes the
        time that is shown and a double click on the bar of the title
        rolls the window up into a bar.
      */
      int x, y;
      mousePosition(lParam, &x, &y);

      modifierFlags = (int)(wParam & (MK_SHIFT | MK_CONTROL | MK_ALT));

      /*
        A window that is rolled up into a bar is unrolled by a double
        click on it, the same way the client of windows does it.  The
        time of the song and the buttons of the transport keep their own
        things, and so do the buttons of the title.
      */
      if (skin.isShaded())
      {
        int action = skin.hitTest(x, y);

        /* the time of the song in the bar of the title */
        if (action == SKIN_ACTION_TIME)
        {
          setTimeLeftMode(!isTimeLeftMode());
          break;
        }

        /* the buttons of the transport in the bar of the title */
        if (action >= SKIN_ACTION_BUTTON &&
            action < SKIN_ACTION_BUTTON + SKIN_BUTTON_COUNT)
        {
          Wasabi::Std::Wnd::sendMessage(hwnd, WM_LBUTTONDOWN, wParam, lParam);
          break;
        }

        /* the buttons of the title have their own things */
        if (action == SKIN_ACTION_MENU || action == SKIN_ACTION_SHADE ||
            action == SKIN_ACTION_MINIMIZE || action == SKIN_ACTION_CLOSE)
        {
          Wasabi::Std::Wnd::sendMessage(hwnd, WM_LBUTTONDOWN, wParam, lParam);
          break;
        }

        /*
          The rest of the bar rolls the window back into a window that
          is not rolled up.
        */
        toggleShade();
        break;
      }

      if (x >= 117 && x <= 266 && y >= 24 && y <= 35)
      {
        showFileInfo();
        break;
      }

      /*
        A double click on the sound of the player goes the other way
        round than a single click does.  The system of macOS gives one message for a
        click, so the way round is the one of the message of the double
        click alone.
      */
      if (x >= 24 && x < 100 && y >= 43 && y < 59)
      {
        if (skin.getState()->playState != 2)
          setAnalyserMode((skin.getState()->analyserMode + 2) % 3);
        break;
      }

      if (x >= 36 && x <= 96 && y >= 26 && y <= 39)
      {
        setTimeLeftMode(!skin.getState()->timeLeftMode);
        break;
      }

      /*
        A double click on the bar of the title rolls the window up into
        a bar.  The buttons
        of the bar are left out of it, for they have their own things.
      */
      if (y < 14 && x < 244)
      {
        toggleShade();
        break;
      }

      break;
    }

    case WM_LBUTTONUP:
    {
      int x, y;
      mousePosition(lParam, &x, &y);

      draggingWindow = false;
      mouseDown = false;

      /* the place in the song is where the mouse let go of the bar */
      int position = skin.getState()->position;

      int action = skin.hitTest(x, y);
      skin.mouseEvent(x, y, -1, 0);

      /*
        The keys of the keyboard that are held down change what the
        buttons do.
      */
      modifierFlags = (int)(wParam & (MK_SHIFT | MK_CONTROL | MK_ALT));
      bool shift = (modifierFlags & MK_SHIFT) != 0;
      bool control = (modifierFlags & MK_CONTROL) != 0;

      /*
        The bars of the volume and of the balance are the sound of the
        player, so the sound is told about them when the mouse comes up.
      */
      if (playback)
      {
        playback->setVolume(skin.getState()->volume);
        playback->setBalance(skin.getState()->balance);
      }

      /*
        The buttons of the transport do their work when the mouse comes
        up over them.  The keys
        of the keyboard that are held down change what they do, the same
        way they do it there.
      */
      if (action >= SKIN_ACTION_BUTTON && action < SKIN_ACTION_BUTTON + SKIN_BUTTON_COUNT)
      {
        int button = action - SKIN_ACTION_BUTTON;

        if (playback)
        {
          switch (button)
          {
            case SKIN_BUTTON_PREVIOUS:
              if (control)
                playback->first();
              else if (shift)
                playback->seekRelative(-5);
              else
                playback->previous();
              break;
            case SKIN_BUTTON_PLAY:
              if (control)
                openUrl();
              else if (shift)
                openFiles();
              else
                playback->play();
              break;
            case SKIN_BUTTON_PAUSE:
              playback->pause();
              break;
            case SKIN_BUTTON_STOP:
              if (control)
                playback->setStopAfterCurrent(!playback->isStopAfterCurrent());
              else if (shift)
                playback->fadeOutAndStop();
              else
                playback->stop();
              break;
            case SKIN_BUTTON_NEXT:
              if (control)
                playback->last();
              else if (shift)
                playback->seekRelative(5);
              else
                playback->next();
              break;
          	default:
          		break;
          }
        }
      }
      else if (action == SKIN_ACTION_EJECT)
      {
        /*
          The button of the files opens the panel of the system, and the
          files that are chosen take the place of the songs of the list
          and they play.  With the control key it opens a place on the
          network and with the shift key a folder.
        */
        if (control)
          openUrl();
        else if (shift)
          openFolder();
        else
          openFiles();
      }
      else if (action >= SKIN_ACTION_CLUTTER && action < SKIN_ACTION_CLUTTER + 5)
      {
        /* the buttons of the clutter bar do their work */
        clutterButton(action - SKIN_ACTION_CLUTTER);
      }
      else if (pressedButton == SKIN_ACTION_POSITION && playback)
      {
        int length = playback->getLength();
        if (length > 0)
          playback->seek((position * length) / 256);
      }

      pressedButton = -1;

      /*
        The buttons of the equalizer and of the playlist change the state
        of the skin, and the windows follow it.
      */
      if (skin.getState()->eqOpen && !equalizerOpen)
        openEqualizer();
      else if (!skin.getState()->eqOpen && equalizerOpen)
        closeEqualizer();

      if (skin.getState()->plOpen && !playlistOpen)
        openPlaylist();
      else if (!skin.getState()->plOpen && playlistOpen)
        closePlaylist();

      Wasabi::Std::Wnd::invalidateRect(hWnd, nullptr);
      break;
    }

    case WM_KEYDOWN:
    case WM_CHAR:
    {
      /* the keys that were held down when the key was pressed */
      int modifiers = (int)((lParam >> 16) & 0xFFFF);
      bool control = (modifiers & KEY_MOD_CONTROL) != 0;
      bool alt = (modifiers & KEY_MOD_ALT) != 0;
      bool shift = (modifiers & KEY_MOD_SHIFT) != 0;
      bool anyModifier = (modifiers & (KEY_MOD_CONTROL | KEY_MOD_ALT | KEY_MOD_SHIFT)) != 0;

      /*
        The keys of the player, with the up and the
        down, and the song goes on and back with the right and the left.
      */
      if (playback)
      {
        switch (wParam)
        {
          case VK_UP:
            volumeUp();
            break;

          case VK_DOWN:
            volumeDown();
            break;

          case VK_RIGHT:
          {
            int time = playback->getTime() + 5000;
            if (time > playback->getLength()) time = playback->getLength();
            playback->seek(time);
            break;
          }

          case VK_LEFT:
          {
            int time = playback->getTime() - 5000;
            if (time < 0) time = 0;
            playback->seek(time);
            break;
          }
        	default:
        		break;
        }
      }

      /*
        The keys of the number pad of the client of windows do the same
        as the letters of them.
      */
      switch (wParam)
      {
        case VK_NUMPAD4:
          if (playback) playback->previous();
          break;

        case VK_NUMPAD5:
          if (playback) playback->play();
          break;

        case VK_NUMPAD6:
          if (playback) playback->next();
          break;

        case VK_NUMPAD7:
          if (playback) playback->seekRelative(-5);
          break;

        case VK_NUMPAD8:
        {
          int volume = playback ? playback->getVolume() + 4 : 0;
          if (volume > 255) volume = 255;
          if (playback) playback->setVolume(volume);
          skin.getState()->volume = volume;
          skin.refresh();
          break;
        }

        case VK_NUMPAD9:
          if (playback) playback->seekRelative(5);
          break;

        case VK_NUMPAD0:
          /* the files of the player open, when the key was pressed */
          openFiles();
          break;
      	default:
      		break;
      }

      if (!anyModifier)
      {
        /*
          The letters belong to the player only while the player is in
          front and the window has the keyboard.  A player that takes the
          letters of the user while he is writing in another application
          is of no use to him.  The shortcuts that carry a modifier are
          left to the player whatever the focus of the window is.
        */
        NSWindow *window = (__bridge NSWindow *)hWnd;
        if (![NSApp isActive] || ![window isKeyWindow])
          return 0;
      }

      /*
        The letters of the keys of the player, with z and b, the
        song plays with x, it pauses with c and it stops with v.
      */
      wchar_t letter = (wchar_t)wParam;

      if (letter >= L'a' && letter <= L'z')
        letter = (wchar_t)(letter - L'a' + L'A');

      if (!anyModifier)
      {
        /*
          The secret word of the client of windows is written in the window
          of the player, the bar of its title is drawn in another way then.
        */
        static const wchar_t secret[] = L"NULLSOFT";
        static int at = 0;

        if (letter == secret[at])
        {
          at++;
          if (!secret[at])
          {
            at = 0;

            skin.getState()->egg = skin.getState()->egg ? 0 : 1;
            skin.refresh();
          }
        }
        else
        {
          at = 0;
        }
      }

      /*
        The keys of the player with the control key held down, the same
        way the client of windows has them.
      */
      if (control)
      {
        /* the bookmarks are changed with the alt key held down as well */
        if (alt && letter == L'I')
        {
          doAction(ACTION_BOOKMARKS);
          return 0;
        }

        switch (letter)
        {
          case L'T':
            /* the time that is gone or the time that is left */
            setTimeLeftMode(!isTimeLeftMode());
            return 0;

          case L'A':
            /* the window is always in front of the other windows */
            setAlwaysOnTop(!isAlwaysOnTop());
            return 0;

          case L'D':
            /* the window is twice the size */
            setDoubleSize(!isDoubleSize());
            return 0;

          case L'Z':
            /* the first song of the list */
            if (playback) playback->first();
            return 0;

          case L'B':
            /* the last song of the list */
            if (playback) playback->last();
            return 0;

          case L'E':
            /* the window of the player follows the mouse */
            skin.getState()->easyMove = skin.getState()->easyMove ? 0 : 1;
            skin.refresh();
            return 0;

          case L'X':
          case L'L':
            /* a place on the network opens; L'L' is with the control key held down */
            openUrl();
            return 0;

          case L'J':
            /* the song goes to the time of it */
            doAction(ACTION_JUMP_TO_TIME);
            return 0;

          case L'V':
            /* the player stops when the song that plays is over */
            if (playback)
              playback->setStopAfterCurrent(!playback->isStopAfterCurrent());
            return 0;

          case L'P':
            /* the window of the settings */
            doAction(ACTION_PREFERENCES);
            return 0;

          case L'O':
            /* the list of the songs is read out of a file */
            openPlaylistFile();
            return 0;

          case L'S':
            /* the list of the songs is written in a file */
            savePlaylistFile();
            return 0;

          case L'N':
            /* the list of the songs begins again */
            playlistWindow.clear();
            return 0;
        	default:
        		break;
        }

        return 0;
      }

      /* the keys of the player with the alt key held down */
      if (alt)
      {
        switch (letter)
        {
          case L'E':
            /* the window of the list of the songs */
            if (playlistOpen)
              closePlaylist();
            else
              openPlaylist();
            return 0;

          case L'G':
            /* the window of the equalizer */
            if (equalizerOpen)
              closeEqualizer();
            else
              openEqualizer();
            return 0;

          case L'V':
            /* the window of the video */
            doAction(ACTION_VIDEO);
            return 0;

          case L'S':
            /* the window of the skins */
            doAction(ACTION_SKIN_BROWSER);
            return 0;

          case L'W':
            /* the window of the player comes to the front */
            bringToFront();
            return 0;

          case L'3':
            /* the information of the song */
            showFileInfo();
            return 0;
        	default:
        		break;
        }

        return 0;
      }

      switch (letter)
      {
        case L'Z':
          /* the song before */
          if (shift)
          {
            if (playback) playback->seekRelative(-5);
          }
          else if (playback)
            playback->previous();
          break;

        case L'X':
          /* the song plays */
          if (shift)
            openFiles();
          else if (playback)
            playback->play();
          break;

        case L'C':
          if (playback) playback->pause();
          break;

        case L'V':
          /* the song stops */
          if (shift)
          {
            if (playback) playback->fadeOutAndStop();
          }
          else if (playback)
            playback->stop();
          break;

        case L'B':
          /* the song after */
          if (shift)
          {
            if (playback) playback->seekRelative(5);
          }
          else if (playback)
            playback->next();
          break;

        case L'J':
          /* the song of the file goes on */
          doAction(ACTION_JUMP_TO_FILE);
          break;

        case L'R':
          /* the list begins again when it is over */
          skin.getState()->repeat = skin.getState()->repeat ? 0 : 1;
          skin.refresh();
          break;

        case L'S':
          /* the songs play in a random order */
          skin.getState()->shuffle = skin.getState()->shuffle ? 0 : 1;
          skin.refresh();
          break;

        case L'L':
          /* the files of the player open, and they take the place of the
             songs of the list */
          if (shift)
            openFolder();
          else
            openFiles();
          break;
      	default:
      		break;
      }
      break;
    }
  	default:
  		break;
  }

  return 0;
}
