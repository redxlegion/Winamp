/*
  Winamp for macOS - the desktop client.

  This is the entry point of the player.  It brings up the window of the
  desktop client, which is drawn by the skin renderer out of the bitmaps
  of a skin.

  The window is a window of the api layer of the player (Wasabi::Std::Wnd,
  which is AppKit on macOS), so the messages of the mouse come the same
  way as they do on windows.
*/

#include <bfc/platform/platform.h>
#include <bfc/wasabi_std.h>
#include <bfc/wasabi_std_wnd.h>
#include <bfc/string/utf8.h>
#include <api/wnd/api_window.h>

#include <dlfcn.h>
#include <locale.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>

#import <AppKit/AppKit.h>
#import <CoreGraphics/CoreGraphics.h>
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

#include "../Winamp/skin/skin_window.h"
#include "../Winamp/text.h"
#include "../Winamp/apple_files.h"
#include "../Winamp/apple_text.h"
#include "../Winamp/skin/skin_menu.h"
#include "../Winamp/skin/skin_archive.h"
#include "../Winamp/skin/skin_files.h"
#include "../Winamp/config/config.h"
#include "../Winamp/config/settings.h"
#include "../Winamp/playback/bookmarks.h"
#include "../Winamp/playback/network.h"
#include "../Winamp/playback/tag.h"
#include "preferences.h"
#include "about.h"
#include "openlocation.h"
#include "mediakeys.h"
#include "jump.h"
#include "bookmarks.h"
#include "metadata.h"
#include "video.h"

#include "../Winamp/skin/skin_artwork.h"
#include "search.h"

/* the directory of the skin that is built into the player */
static const char *BUILTIN_SKIN =
#ifdef WINAMP_BUILTIN_SKIN
  WINAMP_BUILTIN_SKIN;
#else
  ".";
#endif

/* the directory the plugins of the player are in */
static const char *PLUGIN_DIR =
#ifdef WINAMP_PLUGIN_DIR
  WINAMP_PLUGIN_DIR;
#else
  "plugins";
#endif

/*
  The player is a bundle of the macOS, and the things that it needs are in
  it, so that the bundle can be copied to any machine and be run there.
  These are the places of them, which are found out of the bundle that is
  run.  When the player is run out of the tree of the build, the places of
  the build are used instead.
*/
static char g_pluginDir[1024];
static char g_builtinSkin[1024];

/* a piece of text of the system is put into a piece of memory */
static void CopyPath(char *out, size_t size, NSString *path)
{
  out[0] = 0;
  if (!path)
    return;

  const char *utf8 = [path UTF8String];
  if (!utf8)
    return;

  strncpy(out, utf8, size - 1);
  out[size - 1] = 0;
}

/* the places of the plugins and of the skin of the player are found */
static void InitResourcePaths()
{
  if (g_pluginDir[0])
    return;

  NSBundle *bundle = [NSBundle mainBundle];
  NSString *root = [bundle bundlePath];
  if (root)
  {
    NSFileManager *files = [NSFileManager defaultManager];
    NSString *plugins = [root stringByAppendingPathComponent:@"Contents/PlugIns"];
    if ([files fileExistsAtPath:plugins])
    {
      CopyPath(g_pluginDir, sizeof(g_pluginDir), plugins);

      NSString *skins = [root stringByAppendingPathComponent:@"Contents/Resources/skins"];
      if ([files fileExistsAtPath:skins])
        CopyPath(g_builtinSkin, sizeof(g_builtinSkin), skins);
    }
  }

  /* out of the bundle, the things are taken from the tree of the build */
  if (!g_pluginDir[0])
    CopyPath(g_pluginDir, sizeof(g_pluginDir), [NSString stringWithUTF8String:PLUGIN_DIR]);
  if (!g_builtinSkin[0])
    CopyPath(g_builtinSkin, sizeof(g_builtinSkin), [NSString stringWithUTF8String:BUILTIN_SKIN]);
}

/* ------------------------------------------------------------------ */
/* The arguments of the program                                        */
/* ------------------------------------------------------------------ */

/*
  The window of the player is painted into a picture.
*/
/*
  The directory of the file of the settings, for the files of the player
  that are kept with the settings.
*/
static std::wstring ConfigDirectory()
{
  const wchar_t *path = Config::getPath();
  if (!path)
    return std::wstring();

  std::wstring wide;
  for (const wchar_t *at = path; *at; at++)
    wide += *at;

  size_t slash = wide.find_last_of(L"/\\");
  if (slash == std::wstring::npos)
    return std::wstring();

  return wide.substr(0, slash);
}

static bool SnapshotView(NSView *view, const char *path)
{
  if (!view || !path)
    return false;

  NSRect bounds = [view bounds];
  if (bounds.size.width <= 0 || bounds.size.height <= 0)
    return false;

  /*
    The window is laid out and painted before it is put into the picture,
    for the parts of it that are drawn when the window is shown are not in
    the picture otherwise.
  */
  [view layoutSubtreeIfNeeded];

  NSWindow *theWindow = [view window];
  if (theWindow)
    [theWindow displayIfNeeded];

  /* the window paints itself into the picture */
  NSBitmapImageRep *rep = [view bitmapImageRepForCachingDisplayInRect:bounds];
  if (!rep)
    return false;

  /*
    The background of the window is painted first, for the letters that
    are white in the dark mode can be seen in the picture.
  */
  NSWindow *window = [view window];
  NSColor *background = window ? [window backgroundColor] : nil;

  if (background)
  {
    NSGraphicsContext *context = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:context];

    [background set];
    NSRectFill(bounds);

    [NSGraphicsContext restoreGraphicsState];
  }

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

struct Options
{
  wchar_t skinDirectory[1024];
  const char *picture;
  const char *archive;
  /* the songs that were named on the command line, the first one first */
  std::vector<std::string> songs;
  bool snapshot;
  bool equalizer;
  bool playlist;
  bool shade;
  bool doubleSize;
  const char *preferences;
  bool metadata;
  bool artwork;
  bool fileInfo;
  bool about;
  bool bookmarks;
  bool openLocation;
};

/*
  Reads the arguments of the program.  The directory of the skin is the
  first thing that is not a switch, and the picture of the window is the
  thing that comes after the switch.  A thing that is not a directory is a
  song that is played.  The skin of the settings is used when the command
  line does not name one.
*/
static void ParseOptions(int argc, char **argv, Options *options, const char *defaultSkin)
{
  options->picture = nullptr;
  options->snapshot = false;
  options->archive = nullptr;
  options->songs.clear();
  options->equalizer = false;
  options->playlist = false;
  options->shade = false;
  options->doubleSize = false;
  options->preferences = nullptr;
  options->metadata = false;
  options->artwork = false;
  options->fileInfo = false;
  options->about = false;
  options->bookmarks = false;
  options->openLocation = false;

  const char *directory = nullptr;
  for (int i = 1; i < argc; i++)
  {
    if (strcmp(argv[i], "--snapshot") == 0)
    {
      options->snapshot = true;
      if (i + 1 < argc)
        options->picture = argv[++i];
      continue;
    }
    if (strcmp(argv[i], "--equalizer") == 0)
    {
      options->equalizer = true;
      continue;
    }
    if (strcmp(argv[i], "--playlist") == 0)
    {
      options->playlist = true;
      continue;
    }
    if (strcmp(argv[i], "--shade") == 0)
    {
      options->shade = true;
      continue;
    }
    if (strcmp(argv[i], "--double-size") == 0)
    {
      options->doubleSize = true;
      continue;
    }
    if (strcmp(argv[i], "--preferences") == 0)
    {
      if (i + 1 < argc)
        options->preferences = argv[++i];
      continue;
    }
    if (strcmp(argv[i], "--metadata") == 0)
    {
      options->metadata = true;
      continue;
    }
    if (strcmp(argv[i], "--about") == 0)
    {
      options->about = true;
      continue;
    }
    if (strcmp(argv[i], "--bookmarks") == 0)
    {
      options->bookmarks = true;
      continue;
    }
    if (strcmp(argv[i], "--open-location") == 0)
    {
      options->openLocation = true;
      continue;
    }
    if (strcmp(argv[i], "--artwork") == 0)
    {
      options->artwork = true;
      continue;
    }
    if (strcmp(argv[i], "--fileinfo") == 0)
    {
      options->fileInfo = true;
      continue;
    }
    if (!directory)
    {
      directory = argv[i];
      continue;
    }

    /* every thing that is not a switch and not the first one is a song */
    options->songs.push_back(argv[i]);
  }

  if (!directory && defaultSkin && defaultSkin[0])
    directory = defaultSkin;

  if (!directory)
    directory = g_builtinSkin;

  /*
    A skin that comes as an archive is unpacked, and the skin is read out of
    the directory that comes from it.
  */
  size_t length = strlen(directory);
  if (length > 4 &&
      strcasecmp(directory + length - 4, ".wsz") == 0)
  {
    options->archive = directory;
    directory = nullptr;
  }

  /* a thing that is not a directory is a song that is played, and it is the first of them */
  if (directory)
  {
    struct stat info;
    if (stat(directory, &info) == 0 && !S_ISDIR(info.st_mode))
    {
      options->songs.insert(options->songs.begin(), directory);
      directory = nullptr;
    }
  }

  if (!directory)
    directory = g_builtinSkin;

  /*
    A skin that is not there is the skin that is built into the player,
    for the settings can name a skin that was taken away, or the skin of
    a version of the player that was moved.
  */
  std::wstring wide = WideFromUtf8(directory);
  {
    std::wstring builtin = WideFromUtf8(g_builtinSkin);
    const wchar_t *inUse = SkinDirectoryInUse(wide.c_str(), builtin.c_str());
    wide = inUse ? inUse : L"";
  }

  /* the name of the skin is in the wide form, and it is put into the place of it in the settings */
  size_t at = 0;
  for (; wide[at] && at < sizeof(options->skinDirectory) / sizeof(*options->skinDirectory) - 1; at++)
    options->skinDirectory[at] = wide[at];
  options->skinDirectory[at] = 0;
}

/* ------------------------------------------------------------------ */
/* The picture of the player at the start                              */
/* ------------------------------------------------------------------ */

/*
  The client of windows shows a picture of itself when it starts, when the
  option of it is on.  The picture goes away by itself, and a click on it
  lets it go sooner.
*/
@interface WinampSplashWindow : NSWindow
- (id)initWithImage:(NSImage *)image;
- (void)closeSplash;
@end

@implementation WinampSplashWindow

- (id)initWithImage:(NSImage *)image
{
  /*
    The size of the window is the size of the picture.
  */
  NSRect frame = NSMakeRect(0, 0, 267, 198);

  self = [super initWithContentRect:frame
                           styleMask:NSWindowStyleMaskBorderless
                             backing:NSBackingStoreBuffered
                               defer:NO];
  if (!self)
    return nil;

  self.releasedWhenClosed = NO;
  self.opaque = NO;
  self.backgroundColor = [NSColor clearColor];
  self.hasShadow = NO;
  self.level = NSNormalWindowLevel;
  self.ignoresMouseEvents = NO;

  NSImageView *view = [[NSImageView alloc] initWithFrame:frame];
  [view setImage:image];
  self.contentView = view;

  return self;
}

/*
  The picture goes away.
*/
- (void)closeSplash
{
  [self close];
}

/*
  A click on the picture lets it go sooner.
*/
- (void)mouseDown:(NSEvent *)event
{
  (void)event;

  [self closeSplash];
}

@end

/*
  The picture of the player is shown when it starts, when the option of
  it is on.  It is in the skin that is built into the player.
*/
static void ShowSplashScreen(SkinWindow *window, int milliseconds)
{
  if (!window || milliseconds <= 0)
    return;

  NSString *path = [NSString stringWithUTF8String:g_builtinSkin];
  if (!path)
    return;

  path = [path stringByAppendingPathComponent:@"splash2.bmp"];

  NSImage *image = [[NSImage alloc] initWithContentsOfFile:path];
  if (!image)
    return;

  WinampSplashWindow *splash = [[WinampSplashWindow alloc] initWithImage:image];
  if (!splash)
    return;

  /* the picture is put in the middle of the screen */
  NSScreen *screen = [NSScreen mainScreen];
  if (screen)
  {
    NSRect place = [splash frame];
    NSSize size = place.size;

    NSRect visible = [screen visibleFrame];
    NSPoint at = NSMakePoint(NSMidX(visible) - size.width / 2,
                             NSMidY(visible) - size.height / 2);

    [splash setFrameOrigin:at];
  }

  [splash orderFront:nil];

  /* the picture goes away by itself */
  [splash performSelector:@selector(closeSplash)
               withObject:nil
               afterDelay:milliseconds / 1000.0];
}

/* ------------------------------------------------------------------ */
/* The menu of the application                                         */
/* ------------------------------------------------------------------ */

/*
  The menu of the application.  Without it there is no way to quit the
  player with the keyboard.
*/
/*
  The file of the list of the songs that the player keeps between the runs.
  It is in the place of the file of the settings.
*/
static std::wstring PlaylistFilePath()
{
  std::wstring path;

  const wchar_t *settings = Config::getPath();
  if (settings)
    path = settings;

  size_t at = path.find_last_of(L'/');
  if (at != std::wstring::npos)
    path = path.substr(0, at + 1);
  else
    path.clear();

  path += L"playlist.m3u";

  return path;
}

static void InstallMenu(void)
{
  NSMenu *mainMenu = [[NSMenu alloc] init];

  NSMenuItem *appItem = [[NSMenuItem alloc] init];
  [mainMenu addItem:appItem];

  NSMenu *appMenu = [[NSMenu alloc] init];
  [appMenu addItemWithTitle:@"Quit Winamp" action:@selector(terminate:) keyEquivalent:@"q"];
  appItem.submenu = appMenu;

  NSApp.mainMenu = mainMenu;
}

/*
  The version of the player.  It is the one that is asked for when the
  player looks for a version of itself that is newer.
*/
static const wchar_t *const kPlayerVersion = L"5.9.2";

/*
  The versions of the player are compared with each other.  They are made of
  the numbers and the points between them, and the numbers are compared one
  after the other.
*/
static int CompareVersions(const wchar_t *a, const wchar_t *b)
{
  while (*a || *b)
  {
    int na = 0;
    int nb = 0;

    while (*a >= L'0' && *a <= L'9')
    {
      na = na * 10 + (*a - L'0');
      a++;
    }

    while (*b >= L'0' && *b <= L'9')
    {
      nb = nb * 10 + (*b - L'0');
      b++;
    }

    if (na != nb)
      return na < nb ? -1 : 1;

    /* the points between the numbers are of no use */
    while (*a && !(*a >= L'0' && *a <= L'9'))
      a++;
    while (*b && !(*b >= L'0' && *b <= L'9'))
      b++;
  }

  return 0;
}

/*
  The answer of the place of the network is the version of the player that
  is the newest one.  When it is newer than the one of this player, the user
  is told about it.
*/
static void VersionChecked(const wchar_t *text, void *context)
{
  if (!text || !text[0])
    return;

  /* the answer is the version of the player and the number of the update */
  wchar_t latest[32];
  int at = 0;
  for (; text[at] && text[at] != L'\r' && text[at] != L'\n' && at < 31; at++)
    latest[at] = text[at];
  latest[at] = 0;

  /* the player is the newest one */
  if (CompareVersions(latest, kPlayerVersion) <= 0)
    return;

  NSString *newest = WinampStringFromWide(latest, wcslen(latest));
  NSString *mine = WinampStringFromWide(kPlayerVersion, wcslen(kPlayerVersion));

  NSAlert *alert = [[NSAlert alloc] init];
  [alert setMessageText:@"There is a newer version of Winamp."];
  [alert setInformativeText:[NSString stringWithFormat:
      @"The newest version of the player is %@, and this one is %@.", newest, mine]];
  [alert addButtonWithTitle:@"OK"];
  [alert runModal];
}

/*
  The player lets the sound card and the threads of the plugins go before
  the process ends, so that they are not torn down under their feet.
*/
@interface WinampDelegate : NSObject <NSApplicationDelegate, WinampPreferencesDelegate>
{
  Playback *_playback;
  SkinWindow *_window;
  Config *_config;

  Bookmarks *_bookmarks;
  WinampVideoWindow *_video;
  bool _saveSettings;

  /* the options of the window of the video */
  bool _videoEnabled;
  bool _videoAutoOpen;
  bool _videoAutoClose;
  bool _videoStopClose;
  bool _videoUpdateSize;

  /* the files that are opened with a double click are put in the list */
  bool _enqueueOnDoubleClick;

  /* the window of the player is not in front when the player is in the
     background */
  bool _dropAlwaysOnTop;

  /* the song that was named on the command line, which macOS gives again
     in the event of opening the files */
  std::vector<std::wstring> _songsFromTheCommandLine;

  /* the keys of the sound of the system are the hotkeys of the player */
  WinampMediaKeys *_mediaKeys;
}
- (void)setPlayback:(Playback *)playback;
- (void)noteSongsFromTheCommandLine:(const std::vector<std::wstring> &)songs;
- (void)setWindow:(SkinWindow *)theWindow;
- (void)setConfig:(Config *)config;
/* the bookmarks of the player */
- (Bookmarks *)bookmarks;
- (void)setBookmarks:(Bookmarks *)bookmarks;
- (void)setMediaKeys:(WinampMediaKeys *)mediaKeys;
- (void)setSaveSettings:(bool)save;
- (void)mediaKey:(NSNumber *)action;
- (void)openFile:(id)sender;
- (void)playSong:(id)sender;
- (void)stopSong:(id)sender;
- (void)stopWithFadeout:(id)sender;
- (void)pauseSong:(id)sender;
- (void)previousSong:(id)sender;
- (void)nextSong:(id)sender;
- (void)toggleStopAfterCurrent:(id)sender;
- (void)backFiveSeconds:(id)sender;
- (void)forwardFiveSeconds:(id)sender;
- (void)startOfList:(id)sender;
- (void)endOfList:(id)sender;
- (void)tenTracksBack:(id)sender;
- (void)tenTracksForward:(id)sender;
- (void)toggleVideo:(id)sender;
- (void)updateVideo;
- (void)performAction:(int)action;
- (void)togglePlaylist:(id)sender;
- (void)toggleEqualizer:(id)sender;
- (void)toggleEqualizerEnabled:(id)sender;
- (void)toggleEqualizerAuto:(id)sender;
- (void)togglePlaylistShade:(id)sender;
- (void)toggleEqualizerShade:(id)sender;
- (void)toggleShuffle:(id)sender;
- (void)toggleRepeat:(id)sender;
- (void)toggleManualAdvance:(id)sender;
- (void)toggleDoubleSize:(id)sender;
- (void)toggleTimeLeft:(id)sender;
- (void)setVisualisationOff:(id)sender;
- (void)setVisualisationSpectrum:(id)sender;
- (void)setVisualisationOscilloscope:(id)sender;
- (void)setVisPlugin:(id)sender;
- (void)toggleAlwaysOnTop:(id)sender;
- (void)addFilesToPlaylist:(id)sender;
- (void)addFolderToPlaylist:(id)sender;
- (void)addUrlToPlaylist:(id)sender;
- (void)openUrl:(id)sender;
- (void)openFolder:(id)sender;
- (std::wstring)askForUrl;
- (void)removeSelectedSongs:(id)sender;
- (void)cropSelectedSongs:(id)sender;
- (void)removeMissingSongs:(id)sender;
- (void)removeDuplicateSongs:(id)sender;
- (void)removeSongFiles:(id)sender;
- (void)movePlaylistSongsUp:(id)sender;
- (void)movePlaylistSongsDown:(id)sender;
- (void)biggerPlaylistFont:(id)sender;
- (void)smallerPlaylistFont:(id)sender;
- (void)resetPlaylistFont:(id)sender;
- (void)rebuildSongTitles:(id)sender;
- (void)generateHtmlPlaylist:(id)sender;
- (void)rateSongs:(id)sender;
- (void)exploreSongFolder:(id)sender;
- (void)showSongInfo:(id)sender;
- (void)editSongMetadata:(id)sender;
- (void)toggleAutoScroll:(id)sender;
- (void)volumeUp:(id)sender;
- (void)volumeDown:(id)sender;
- (void)toggleEasyMove:(id)sender;
- (void)rateCurrentSong:(id)sender;
- (void)editPlaylistEntry:(id)sender;
- (void)selectAllSongs:(id)sender;
- (void)selectNoneSongs:(id)sender;
- (void)invertPlaylistSelection:(id)sender;
- (void)clearPlaylist:(id)sender;
- (void)sortPlaylistByTitle:(id)sender;
- (void)sortPlaylistByArtist:(id)sender;
- (void)sortPlaylistByAlbum:(id)sender;
- (void)sortPlaylistByRating:(id)sender;
- (void)sortPlaylistByFile:(id)sender;
- (void)sortPlaylistByPath:(id)sender;
- (void)sortPlaylistByLength:(id)sender;
- (void)reversePlaylist:(id)sender;
- (void)randomizePlaylist:(id)sender;
- (void)playSelectedSongs:(id)sender;
- (void)showPlayingSong:(id)sender;
- (void)openPlaylistFile:(id)sender;
- (void)savePlaylistFile:(id)sender;
- (void)aboutWinamp:(id)sender;
- (void)showPreferences:(id)sender;
- (void)editBookmarks:(id)sender;
- (void)bookmarkSongs:(id)sender;
- (void)addCurrentBookmark:(id)sender;
- (void)playBookmark:(id)sender;
- (void)showSkinBrowser:(id)sender;
- (void)getMoreSkins:(id)sender;
- (void)jumpToTime:(id)sender;
- (void)jumpToFile:(id)sender;
- (void)preferencesDidChooseSkin:(NSString *)directory;
- (void)preferencesDidSetOption:(NSString *)option enabled:(BOOL)enabled;
- (void)preferencesDidSetPlaylistOptions;
- (void)preferencesDidSetVideoOptions;
- (void)preferencesDidSetTitleOptions;
- (void)preferencesDidSetPlaybackOptions;
- (void)preferencesDidSetVisualisationOptions;
- (void)preferencesDidSetFileTypesOptions;
- (void)preferencesDidSetNetworkOptions;
- (void)loadVideoOptions;
- (void)loadEnqueueOnDoubleClick;
- (void)loadNetworkOptions;
- (void)checkForNewVersion;
- (void)loadPreset:(id)sender;
- (void)loadDefaultPreset:(id)sender;
- (void)savePresetAs:(id)sender;
- (void)saveDefaultPreset:(id)sender;
- (void)deletePreset:(id)sender;
- (void)loadFromFile:(id)sender;
- (void)saveToFile:(id)sender;
- (void)saveSongPreset:(id)sender;
- (void)deleteSongPreset:(id)sender;
- (const wchar_t *)wideFromString:(NSString *)text;
@end

/*
  The actions of the player are done by the object that has the window of
  it.
*/
static void OnPlayerAction(void *context, int action)
{
  [(__bridge WinampDelegate *)context performAction:action];
}

@implementation WinampDelegate

/*
  The songs that were named on the command line are put in the list of the
  songs when the player starts.  macOS gives the songs again in the event of
  opening the files, so they are remembered here, to keep them from being
  put in the list twice.
*/
- (void)noteSongsFromTheCommandLine:(const std::vector<std::wstring> &)songs
{
  _songsFromTheCommandLine = songs;
}

- (void)setPlayback:(Playback *)playback
{
  _playback = playback;
}

- (void)setWindow:(SkinWindow *)window
{
  _window = window;
}

- (void)setConfig:(Config *)config
{
  _config = config;
}

/* the bookmarks of the player */
- (Bookmarks *)bookmarks
{
  return _bookmarks;
}

- (void)setBookmarks:(Bookmarks *)bookmarks
{
  _bookmarks = bookmarks;
}

/*
  The keys of the sound of the system are the hotkeys of the player.  The
  object that listens for them is kept here, for the listener of them lives
  as long as the player lives.
*/
- (void)setMediaKeys:(WinampMediaKeys *)mediaKeys
{
  _mediaKeys = mediaKeys;
}

- (void)setSaveSettings:(bool)save
{
  _saveSettings = save;
}

/*
  A key of the sound of the system is pressed, so the player does what the
  key tells it to do, with the hotkeys of the plugin of them.
*/
- (void)mediaKey:(NSNumber *)action
{
  switch ([action intValue])
  {
    case MEDIA_KEY_PLAY:
      [self playSong:nil];
      break;

    case MEDIA_KEY_NEXT:
      [self nextSong:nil];
      break;

    case MEDIA_KEY_PREVIOUS:
      [self previousSong:nil];
      break;

    case MEDIA_KEY_FORWARD:
      [self forwardFiveSeconds:nil];
      break;

    case MEDIA_KEY_BACK:
      [self backFiveSeconds:nil];
      break;

    default:
      break;
  }
}

/*
  The window of the video is opened and closed.
*/
- (void)toggleVideo:(id)sender
{
  if (!_video)
  {
    _video = [[WinampVideoWindow alloc] initWithPlayback:_playback];
    [self loadVideoOptions];
  }

  [_video toggle];
}

/*
  The actions of the player that the window of the system does.
*/
- (void)performAction:(int)action
{
  switch (action)
  {
    case SkinWindow::ACTION_SKIN_BROWSER:
      WinampShowPreferences(_window, _config, self, @"skins");
      break;

    case SkinWindow::ACTION_PREFERENCES:
      WinampShowPreferences(_window, _config, self, @"player");
      break;

    case SkinWindow::ACTION_BOOKMARKS:
      WinampShowBookmarks(_window, _bookmarks);
      break;

    case SkinWindow::ACTION_JUMP_TO_TIME:
      WinampShowJumpToTime(_window);
      break;

    case SkinWindow::ACTION_JUMP_TO_FILE:
      WinampShowJumpToFile(_window);
      break;

    case SkinWindow::ACTION_VIDEO:
      [self toggleVideo:nil];
      break;

    case SkinWindow::ACTION_ADD_URL:
      [self addUrlToPlaylist:nil];
      break;

    case SkinWindow::ACTION_OPEN_URL:
      [self openUrl:nil];
      break;

    case SkinWindow::ACTION_EDIT_ENTRY:
      [self editPlaylistEntry:nil];
      break;

    case SkinWindow::ACTION_SEARCH:
      WinampShowSearch(_window);
      break;

    case SkinWindow::ACTION_REFRESH_SKIN:
      if (_window)
        _window->reloadSkin();
      break;

    case SkinWindow::ACTION_OPEN_PLAYLIST:
      [self openPlaylistFile:nil];
      break;

    case SkinWindow::ACTION_SAVE_PLAYLIST:
      [self savePlaylistFile:nil];
      break;

    case SkinWindow::ACTION_ABOUT:
      [self aboutWinamp:nil];
      break;

    case SkinWindow::ACTION_BOOKMARK_SONGS:
      [self bookmarkSongs:nil];
      break;

    case SkinWindow::ACTION_FILE_INFO:
      [self showSongInfo:nil];
      break;

    case SkinWindow::ACTION_GENERATE_HTML:
      [self generateHtmlPlaylist:nil];
      break;

    case SkinWindow::ACTION_ALWAYS_ON_TOP:
      [self toggleAlwaysOnTop:nil];
      break;

    case SkinWindow::ACTION_EXPLORE_FOLDER:
      [self exploreSongFolder:nil];
      break;

    case SkinWindow::ACTION_REBUILD_TITLES:
      [self rebuildSongTitles:nil];
      break;
  	default:
  		break;
  }
}

/*
  The picture of the song that plays is shown in the window of the video.
  A song that has no picture in it takes the window away.
*/
- (void)updateVideo
{
  if (!_playback)
    return;

  /* the video is not wanted, so there is no window of it */
  if (!_videoEnabled)
    return;

  Playlist *list = _playback->getPlaylist();
  int current = list->getCurrent();
  if (current < 0)
  {
    if (_video && _videoAutoClose)
      [_video closeVideo];
    return;
  }

  const wchar_t *file = list->getFile(current);
  if (!file || !file[0])
  {
    if (_video && _videoAutoClose)
      [_video closeVideo];
    return;
  }

  /* the name of the file is made of the wide characters of it */
  NSString *path = WinampStringFromWide(file, wcslen(file));
  if (!path)
  {
    if (_video && _videoAutoClose)
      [_video closeVideo];
    return;
  }

  /* the songs that have no picture in them are not shown in the window */
  bool isMovie = false;

  NSURL *url = [NSURL fileURLWithPath:path];
  if (url)
  {
    UTType *kind = nil;
    if ([url getResourceValue:&kind forKey:NSURLContentTypeKey error:nil] && kind)
    {
      /* the kind of the file is a picture when it is a film */
      UTType *film = [UTType typeWithIdentifier:@"public.movie"];
      isMovie = film && [kind conformsToType:film];
    }
  }

  if (!isMovie)
  {
    if (_video && _videoAutoClose)
      [_video closeVideo];
    return;
  }

  if (!_video)
  {
    _video = [[WinampVideoWindow alloc] initWithPlayback:_playback];
    [self loadVideoOptions];
  }

  [_video showPath:path];
}

- (void)togglePlaylist:(id)sender
{
  if (!_window)
    return;

  if (_window->isPlaylistOpen())
    _window->closePlaylist();
  else
    _window->openPlaylist();
}

- (void)toggleEqualizer:(id)sender
{
  if (!_window)
    return;

  if (_window->isEqualizerOpen())
    _window->closeEqualizer();
  else
    _window->openEqualizer();
}

/*
  The bands of the sound of the equalizer are used, or they are not.
*/
- (void)toggleEqualizerEnabled:(id)sender
{
  if (!_playback)
    return;

  Equalizer *equalizer = _playback->getEqualizer();
  if (!equalizer)
    return;

  equalizer->setEnabled(!equalizer->isEnabled());

  _window->getEqualizerWindow()->refresh();
}

/*
  The settings of the song that plays are used by the equalizer, or they are
  not.
*/
- (void)toggleEqualizerAuto:(id)sender
{
  if (!_playback)
    return;

  Equalizer *equalizer = _playback->getEqualizer();
  if (!equalizer)
    return;

  equalizer->setAuto(!equalizer->isAuto());

  _window->getEqualizerWindow()->refresh();
}

/*
  The window of the list of the songs rolls up into a bar, or it comes back
  from the bar.
*/
- (void)togglePlaylistShade:(id)sender
{
  if (!_window)
    return;

  if (!_window->isPlaylistOpen())
    _window->openPlaylist();

  _window->getPlaylistWindow()->toggleShade();
}

/*
  The window of the equalizer rolls up into a bar, or it comes back from the
  bar.
*/
- (void)toggleEqualizerShade:(id)sender
{
  if (!_window)
    return;

  if (!_window->isEqualizerOpen())
    _window->openEqualizer();

  _window->getEqualizerWindow()->toggleShade();
}

/*
  The files that are chosen take the place of the songs of the list of the
  player and they are played.
*/
- (void)openFile:(id)sender
{
  if (!_window)
    return;

  _window->openFiles();
}

/*
  The songs of the player do what the buttons of the window do.
*/
- (void)playSong:(id)sender
{
  if (!_playback)
    return;

  _playback->play();
}

- (void)stopSong:(id)sender
{
  if (!_playback)
    return;

  _playback->stop();
}

/*
  The sound goes down little by little and the player stops.
*/
- (void)stopWithFadeout:(id)sender
{
  if (!_playback)
    return;

  _playback->fadeOutAndStop();
}

- (void)pauseSong:(id)sender
{
  if (!_playback)
    return;

  _playback->pause();
}

- (void)previousSong:(id)sender
{
  if (!_playback)
    return;

  _playback->previous();
}

- (void)nextSong:(id)sender
{
  if (!_playback)
    return;

  _playback->next();
}

/*
  The player stops when the song that plays is over.
*/
- (void)toggleStopAfterCurrent:(id)sender
{
  if (!_playback)
    return;

  _playback->setStopAfterCurrent(!_playback->isStopAfterCurrent());
}

/* the song goes back five seconds.*/
- (void)backFiveSeconds:(id)sender
{
  if (!_playback)
    return;

  int time = _playback->getTime() - 5000;
  if (time < 0)
    time = 0;

  _playback->seek(time);
}

/* the song goes on five seconds.*/
- (void)forwardFiveSeconds:(id)sender
{
  if (!_playback)
    return;

  int time = _playback->getTime() + 5000;
  if (time > _playback->getLength())
    time = _playback->getLength();

  _playback->seek(time);
}

/* the first song of the list plays */
- (void)startOfList:(id)sender
{
  if (!_playback)
    return;

  _playback->first();
}

/* the last song of the list plays */
- (void)endOfList:(id)sender
{
  if (!_playback)
    return;

  _playback->last();
}

/* the song that is ten songs back plays */
- (void)tenTracksBack:(id)sender
{
  if (!_playback)
    return;

  _playback->jumpBack(10);
}

/* the song that is ten songs away plays */
- (void)tenTracksForward:(id)sender
{
  if (!_playback)
    return;

  _playback->jumpForward(10);
}

/* the switch of the shuffle of the player */
- (void)toggleShuffle:(id)sender
{
  if (!_window)
    return;

  SkinState *state = _window->getSkin()->getState();
  state->shuffle = state->shuffle ? 0 : 1;
  _window->refresh();
}

/*
  The sound of the player goes louder and quieter.
*/
- (void)volumeUp:(id)sender
{
  if (_window)
    _window->volumeUp();
}

- (void)volumeDown:(id)sender
{
  if (_window)
    _window->volumeDown();
}

/* the switch of the repeat of the player */
- (void)toggleRepeat:(id)sender
{
  if (!_window)
    return;

  SkinState *state = _window->getSkin()->getState();
  state->repeat = state->repeat ? 0 : 1;
  _window->refresh();
}

/*
  The list of the songs does not go on by itself when the song is over, when
  the switch of the manual advance is on.
*/
- (void)toggleManualAdvance:(id)sender
{
  if (!_window)
    return;

  SkinState *state = _window->getSkin()->getState();
  state->manualAdvance = state->manualAdvance ? 0 : 1;
  _window->refresh();
}

/*
  The window of the player is made twice the size.
*/
- (void)toggleDoubleSize:(id)sender
{
  if (!_window)
    return;

  _window->setDoubleSize(!_window->isDoubleSize());
}

/* The time of the song is the time that is gone, or the time that is left. */
- (void)toggleTimeLeft:(id)sender
{
  if (!_window)
    return;

  _window->setTimeLeftMode(!_window->isTimeLeftMode());
}

/*
  The analyser of the window shows nothing at all.
*/
- (void)setVisualisationOff:(id)sender
{
  if (!_window)
    return;

  _window->setAnalyserMode(0);
}

/*
  The analyser of the window shows the bands of the spectrum.
*/
- (void)setVisualisationSpectrum:(id)sender
{
  if (!_window)
    return;

  _window->setAnalyserMode(1);
}

/*
  The analyser of the window shows the shape of the sound.
*/
- (void)setVisualisationOscilloscope:(id)sender
{
  if (!_window)
    return;

  _window->setAnalyserMode(2);
}

/*
  A plugin of the visualiser draws the sound of the song in a window of its
  own.
*/
- (void)setVisPlugin:(id)sender
{
  if (!_window)
    return;

  NSString *name = [sender representedObject];
  if (![name isKindOfClass:[NSString class]])
    return;

  std::wstring wide = WideFromUtf8([name UTF8String]);

  _window->setVisPlugin(wide.c_str());

  /* the plugin of the visualiser is kept between the runs */
  _config->setString(SETTINGS_SECTION_PLAYER, "vis_plugin", wide.c_str());
}

/* the window of the player is always in front of the other windows */
- (void)toggleAlwaysOnTop:(id)sender
{
  if (!_window)
    return;

  _window->setAlwaysOnTop(!_window->isAlwaysOnTop());
}

/*
  The list of the songs is changed by the menu of it.
*/
/*
  The songs come in the list of the player.
*/
- (void)addFilesToPlaylist:(id)sender
{
  if (!_window)
    return;

  _window->addFilesToPlaylist();
}

- (void)addFolderToPlaylist:(id)sender
{
  if (!_window)
    return;

  _window->addFolderToPlaylist();
}

/*
  The songs of the folder take the place of the songs of the list of the
  player, with the shift key held down.
*/
- (void)openFolder:(id)sender
{
  if (!_window)
    return;

  _window->openFolder();
}

/*
  A place on the network is put in the list of the songs.
*/
- (void)addUrlToPlaylist:(id)sender
{
  if (!_window)
    return;

  _window->addUrlToPlaylist();
}

/*
  A place on the network is put in the list of the songs and plays.
*/
- (void)openUrl:(id)sender
{
  if (!_window)
    return;

  _window->openUrl();
}

/*
  The place on the network is asked for.  The window that asks for it has
  the places that were used before in it.
*/
- (std::wstring)askForUrl
{
  std::wstring place;

  WinampAskForLocation(_config, &place);

  return place;
}

- (void)removeSelectedSongs:(id)sender
{
  if (!_window)
    return;

  _window->getPlaylistWindow()->removeSelected();
}

- (void)cropSelectedSongs:(id)sender
{
  if (!_window)
    return;

  _window->getPlaylistWindow()->cropSelected();
}

- (void)removeMissingSongs:(id)sender
{
  if (!_window)
    return;

  _window->getPlaylistWindow()->removeMissing();
}

/*
  The songs that are in the list more than once are taken out of it.
*/
- (void)removeDuplicateSongs:(id)sender
{
  if (!_window)
    return;

  _window->getPlaylistWindow()->removeDuplicates();
}

/*
  The songs that are chosen are moved up or down in the list.
*/
- (void)movePlaylistSongsUp:(id)sender
{
  if (!_window)
    return;

  _window->getPlaylistWindow()->moveSelectedUp();
}

- (void)movePlaylistSongsDown:(id)sender
{
  if (!_window)
    return;

  _window->getPlaylistWindow()->moveSelectedDown();
}

/* the names of the songs of the list are made bigger or smaller */
- (void)biggerPlaylistFont:(id)sender
{
  if (!_window)
    return;

  _window->getPlaylistWindow()->biggerFont();
}

- (void)smallerPlaylistFont:(id)sender
{
  if (!_window)
    return;

  _window->getPlaylistWindow()->smallerFont();
}

- (void)resetPlaylistFont:(id)sender
{
  if (!_window)
    return;

  _window->getPlaylistWindow()->resetFont();
}

/*
  The songs of the list are taken out of the disk.
*/
- (void)removeSongFiles:(id)sender
{
  if (!_window)
    return;

  _window->getPlaylistWindow()->removeFilesFromDisk();
}

/*
  The names of the songs of the list are read out of their files again.
*/
- (void)rebuildSongTitles:(id)sender
{
  if (!_window)
    return;

  _window->getPlaylistWindow()->rebuildTitles();
}

/*
  The list of the songs is written as a page of the system.
*/
- (void)generateHtmlPlaylist:(id)sender
{
  if (!_window)
    return;

  NSSavePanel *panel = [NSSavePanel savePanel];
  [panel setMessage:@"Save the list of the songs as a page"];
  [panel setNameFieldStringValue:@"playlist.html"];

  if ([panel runModal] != NSModalResponseOK)
    return;

  NSURL *url = [panel URL];
  if (!url)
    return;

  const char *path = url.fileSystemRepresentation;
  if (!path || !path[0])
    return;

  std::wstring name = WideFromUtf8(path);

  if (!_window->getPlaylistWindow()->saveAsHtml(name.c_str()))
  {
    NSAlert *alert = [[NSAlert alloc] init];
    [alert setMessageText:@"The list of the songs could not be written."];
    [alert addButtonWithTitle:@"OK"];
    [alert runModal];
  }
}

/*
  The rate that is given to the songs of the list is written into their
  files.
*/
- (void)rateSongs:(id)sender
{
  if (!_window)
    return;

  NSMenuItem *item = (NSMenuItem *)sender;
  NSString *rating = [item representedObject];
  if (!rating)
    return;

  _window->getPlaylistWindow()->rateSelected([rating intValue]);
}

/*
  The folder of the songs of the list opens.
*/
- (void)exploreSongFolder:(id)sender
{
  if (!_window)
    return;

  Playlist *list = _playback ? _playback->getPlaylist() : nullptr;
  if (!list)
    return;

  for (int i = 0; i < list->getCount(); i++)
  {
    if (!list->isSelected(i))
      continue;

    const wchar_t *file = list->getFile(i);
    if (!file || !file[0])
      continue;

    /* the folder of the song is the way to it without the name of it */
    std::wstring folder = file;
    size_t at = folder.find_last_of(L"/\\");
    if (at == std::wstring::npos)
      continue;

    folder = folder.substr(0, at);

    NSString *path = WinampStringFromWide(folder.c_str(), folder.size());
    if (!path)
      continue;

    [[NSWorkspace sharedWorkspace] openURL:[NSURL fileURLWithPath:path]];
    return;
  }
}

/*
  The information of the songs of the list opens.
*/
- (void)showSongInfo:(id)sender
{
  if (!_window)
    return;

  _window->showFileInfo();
}

/*
  The name of a song of the list is changed.

  The client of windows changes the file of the song, and the name of
  the song comes out of the new file, so the window of it has the old
  name of the file and the new one in it.
*/
- (void)editPlaylistEntry:(id)sender
{
  if (!_window)
    return;

  Playlist *list = _playback ? _playback->getPlaylist() : nullptr;
  if (!list)
    return;

  /* the song that is chosen */
  int index = -1;
  for (int i = 0; i < list->getCount(); i++)
  {
    if (list->isSelected(i))
    {
      index = i;
      break;
    }
  }

  if (index < 0)
    return;

  const wchar_t *file = list->getFile(index);
  if (!file || !file[0])
    return;

  NSString *path = WinampStringFromWide(file, wcslen(file));
  if (!path)
    return;

  NSAlert *alert = [[NSAlert alloc] init];
  [alert setMessageText:@"Edit playlist entry"];
  [alert addButtonWithTitle:@"OK"];
  [alert addButtonWithTitle:@"Cancel"];

  /* the old name of the file and the new one */
  NSView *accessory = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 440, 66)];

  NSTextField *oldLabel = [NSTextField labelWithString:@"Old"];
  [oldLabel setFrame:NSMakeRect(0, 42, 40, 17)];
  [accessory addSubview:oldLabel];

  NSTextField *oldField = [[NSTextField alloc] initWithFrame:NSMakeRect(44, 40, 396, 22)];
  [oldField setStringValue:path];
  [oldField setEditable:NO];
  [oldField setSelectable:YES];
  [accessory addSubview:oldField];

  NSTextField *newLabel = [NSTextField labelWithString:@"New"];
  [newLabel setFrame:NSMakeRect(0, 12, 40, 17)];
  [accessory addSubview:newLabel];

  NSTextField *newField = [[NSTextField alloc] initWithFrame:NSMakeRect(44, 10, 396, 22)];
  [newField setStringValue:path];
  [accessory addSubview:newField];

  [alert setAccessoryView:accessory];
  [[alert window] setInitialFirstResponder:newField];

  if ([alert runModal] != NSAlertFirstButtonReturn)
    return;

  NSString *text = [newField stringValue];
  if (!text || !text.length)
    return;

  std::wstring wide = WinampWideFromString(text);
  if (wide.empty())
    return;

  /* The name of the song and how long it is are read out of the new file. */
  wchar_t title[512];
  title[0] = 0;
  int length = -1;

  if (_playback && _playback->getFileInfo(wide.c_str(), title, 512, &length))
    _window->getPlaylistWindow()->setEntryFile(index, wide.c_str(), title,
                                               length > 0 ? length / 1000 : -1);
  else
    _window->getPlaylistWindow()->setEntryFile(index, wide.c_str(), nullptr, -1);
}

- (void)invertPlaylistSelection:(id)sender
{
  if (!_window)
    return;

  _window->getPlaylistWindow()->invertSelection();
}

- (void)reversePlaylist:(id)sender
{
  if (!_window)
    return;

  _window->getPlaylistWindow()->reverse();
}

- (void)randomizePlaylist:(id)sender
{
  if (!_window)
    return;

  _window->getPlaylistWindow()->shuffle();
}

/*
  The song that plays is shown in the list of the songs.
*/
- (void)showPlayingSong:(id)sender
{
  if (!_window)
    return;

  _window->getPlaylistWindow()->showPlayingSong();
}

/*
  The songs that are chosen play, one after the other.
*/
- (void)playSelectedSongs:(id)sender
{
  if (!_window)
    return;

  SkinPlaylistWindow *playlist = _window->getPlaylistWindow();
  if (!playlist || !playlist->getPlaylist())
    return;

  Playlist *list = playlist->getPlaylist();

  int chosen = 0;
  int first = -1;

  for (int i = 0; i < list->getCount(); i++)
  {
    if (!list->isSelected(i))
      continue;

    if (first < 0)
      first = i;

    chosen++;
  }

  if (first < 0)
    return;

  if (_playback)
    _playback->playFile(first);
}

/*
  The list of the songs is written in a file and read from one.
*/
- (void)openPlaylistFile:(id)sender
{
  if (!_window)
    return;

  _window->openPlaylistFile();
}

- (void)savePlaylistFile:(id)sender
{
  if (!_window)
    return;

  _window->savePlaylistFile();
}

- (void)selectAllSongs:(id)sender
{
  if (!_window)
    return;

  _window->getPlaylistWindow()->selectAll();
}

- (void)selectNoneSongs:(id)sender
{
  if (!_window)
    return;

  _window->getPlaylistWindow()->selectNone();
}

- (void)clearPlaylist:(id)sender
{
  if (!_window)
    return;

  _window->getPlaylistWindow()->clear();
}

- (void)sortPlaylistByTitle:(id)sender
{
  if (!_window)
    return;

  _window->getPlaylistWindow()->sort(PLAYLIST_SORT_TITLE);
}

/*
  The songs of the list are put in order by the one who made them.
*/
- (void)sortPlaylistByArtist:(id)sender
{
  if (!_window)
    return;

  _window->getPlaylistWindow()->sort(PLAYLIST_SORT_ARTIST);
}

/*
  The songs of the list are put in order by the album of them.
*/
- (void)sortPlaylistByAlbum:(id)sender
{
  if (!_window)
    return;

  _window->getPlaylistWindow()->sort(PLAYLIST_SORT_ALBUM);
}

/*
  The songs of the list are put in order by the rate that is given to them.
*/
- (void)sortPlaylistByRating:(id)sender
{
  if (!_window)
    return;

  _window->getPlaylistWindow()->sort(PLAYLIST_SORT_RATING);
}

- (void)sortPlaylistByFile:(id)sender
{
  if (!_window)
    return;

  _window->getPlaylistWindow()->sort(PLAYLIST_SORT_FILE);
}

/*
  The songs of the list are put in order by the way to them and by the name
  of the file.
*/
- (void)sortPlaylistByPath:(id)sender
{
  if (!_window)
    return;

  _window->getPlaylistWindow()->sort(PLAYLIST_SORT_PATH);
}

/*
  The songs of the list are put in order by the length of them.
*/
- (void)sortPlaylistByLength:(id)sender
{
  if (!_window)
    return;

  _window->getPlaylistWindow()->sort(PLAYLIST_SORT_LENGTH);
}

/* the window that says what this player is */
- (void)aboutWinamp:(id)sender
{
  WinampShowAbout(_window, _config);
}

/*
  The window of the preferences opens.
*/
- (void)showPreferences:(id)sender
{
  if (!_window)
    return;

  WinampShowPreferences(_window, _config, self, @"player");
}

/*
  The browser of the skins opens: the window of the preferences with the page of the skins.
*/
/* The place of the skins of the player opens in the browser of the system. */
- (void)getMoreSkins:(id)sender
{
  NSURL *url = [NSURL URLWithString:@"https://www.winamp.com/skins/"];
  if (!url)
    return;

  [[NSWorkspace sharedWorkspace] openURL:url];
}

- (void)showSkinBrowser:(id)sender
{
  if (!_window)
    return;

  WinampShowPreferences(_window, _config, self, @"skins");
}

/*
  The songs that are chosen are kept for later.
*/
- (void)bookmarkSongs:(id)sender
{
  if (!_playback || !_bookmarks)
    return;

  Playlist *list = _playback->getPlaylist();

  for (int i = 0; i < list->getCount(); i++)
  {
    if (!list->isSelected(i))
      continue;

    const wchar_t *file = list->getFile(i);
    const wchar_t *title = list->getTitle(i);
    if (!file || !file[0] || !title || !title[0])
      continue;

    _bookmarks->add(file, title);
  }
}

/*
  The name of the song scrolls by itself, or it does not.
*/
- (void)toggleAutoScroll:(id)sender
{
  if (!_window)
    return;

  SkinState *state = _window->getSkin()->getState();
  state->autoScroll = state->autoScroll ? 0 : 1;

  _window->refresh();
}

/*
  The window of the player follows the mouse, or it does not.
*/
- (void)toggleEasyMove:(id)sender
{
  if (!_window)
    return;

  SkinState *state = _window->getSkin()->getState();
  state->easyMove = state->easyMove ? 0 : 1;

  _window->refresh();
}

/*
  The rate that is given to the song that plays is written into the file of
  it.
*/
- (void)rateCurrentSong:(id)sender
{
  if (!_playback)
    return;

  NSMenuItem *item = (NSMenuItem *)sender;
  NSString *rating = [item representedObject];
  if (!rating)
    return;

  Playlist *list = _playback->getPlaylist();
  int current = list->getCurrent();
  if (current < 0)
    return;

  const wchar_t *file = list->getFile(current);
  if (!file || !file[0])
    return;

  TagWriteRating(file, [rating intValue]);
}

/*
  The names of the songs that are chosen are changed.
*/
- (void)editSongMetadata:(id)sender
{
  if (!_window)
    return;

  WinampShowMetadata(_window);
}

/*
  The window of the bookmarks opens.
*/
- (void)editBookmarks:(id)sender
{
  if (!_window || !_bookmarks)
    return;

  WinampShowBookmarks(_window, _bookmarks);
}

/*
  The song that plays is kept for later.
*/
- (void)addCurrentBookmark:(id)sender
{
  if (!_playback || !_bookmarks)
    return;

  Playlist *list = _playback->getPlaylist();
  int current = list->getCurrent();
  if (current < 0)
    return;

  const wchar_t *file = list->getFile(current);
  const wchar_t *title = list->getTitle(current);
  if (!file || !file[0] || !title || !title[0])
    return;

  _bookmarks->add(file, title);
}

/*
  The song of the bookmark that is chosen plays.
*/
- (void)playBookmark:(id)sender
{
  if (!_playback || !_window)
    return;

  NSMenuItem *item = (NSMenuItem *)sender;
  NSString *file = [item representedObject];
  if (!file || !file.length)
    return;

  std::wstring wide = WinampWideFromString(file);

  if (wide.empty())
    return;

  /* the song is put in the list of the songs and it plays */
  Playlist *list = _playback->getPlaylist();
  list->clear();
  list->addFile(wide.c_str());

  _playback->playFile(0);
  _window->getPlaylistWindow()->songsChanged();
}

/*
  The window of the time opens.
*/
- (void)jumpToTime:(id)sender
{
  if (!_window)
    return;

  WinampShowJumpToTime(_window);
}

/*
  The window of the list of the songs opens.
*/
- (void)jumpToFile:(id)sender
{
  if (!_window)
    return;

  WinampShowJumpToFile(_window);
}

/*
  The path of the skin that is kept in the settings.  The skin that is
  built into the player is kept as nothing, for the player comes up with
  it when the settings name no skin, and so it comes up with it even when
  the app is moved.
*/
static std::wstring SkinToKeep(SkinWindow *window)
{
  if (!window)
    return std::wstring();

  std::wstring builtin = WideFromUtf8(g_builtinSkin);

  return SkinForSettings(window->getSkinDirectory(), builtin.c_str());
}

/*
  Another skin is chosen, when another skin is chosen.
*/
- (void)preferencesDidChooseSkin:(NSString *)directory
{
  if (!_window || !directory)
    return;

  std::wstring wide = WideFromUtf8(directory.fileSystemRepresentation);

  if (!_window->loadSkin(wide.c_str()))
  {
    /* the skin cannot be loaded, and the user is told of it */
    NSAlert *alert = [[NSAlert alloc] init];
    [alert setMessageText:@"The skin cannot be loaded."];
    [alert setInformativeText:directory];
    [alert addButtonWithTitle:@"OK"];
    [alert runModal];
    return;
  }

  /*
    The skin that is in use is kept in the settings of the player.  The
    skin that is built into the player is kept as nothing, for the player
    comes up with it even when the app is moved.
  */
  if (_config)
    _config->setString(SETTINGS_SECTION_PLAYER, "skin", SkinToKeep(_window).c_str());
}

/*
  An option of the player is turned on or off.
*/
- (void)preferencesDidSetOption:(NSString *)option enabled:(BOOL)enabled
{
  if (!_window || !option)
    return;

  if ([option isEqualToString:@"alwaysontop"])
    _window->setAlwaysOnTop(enabled);
  else if ([option isEqualToString:@"dsize"])
    _window->setDoubleSize(enabled);
  else if ([option isEqualToString:@"timeleft"])
    _window->setTimeLeftMode(enabled);
  else if ([option isEqualToString:@"shuffle"])
  {
    _window->getSkin()->getState()->shuffle = enabled ? 1 : 0;
    _window->refresh();
  }
  else if ([option isEqualToString:@"repeat"])
  {
    _window->getSkin()->getState()->repeat = enabled ? 1 : 0;
    _window->refresh();
  }
  else if ([option isEqualToString:@"oldschoolbuttons"])
  {
    _window->setOldSchoolPlaylistButtons(enabled);

    SkinPlaylistWindow *playlist = _window->getPlaylistWindow();
    if (playlist)
      playlist->setOldSchoolButtons(enabled);
  }
  else if ([option isEqualToString:@"randomskin"])
    _window->setRandomSkin(enabled);
  else if ([option isEqualToString:@"dotitlenum"])
  {
    _window->getSkin()->getState()->showSongNumber = enabled;
    _window->refresh();
  }
  else if ([option isEqualToString:@"pladv"])
  {
    _window->getSkin()->getState()->manualAdvance = enabled ? 0 : 1;
    _window->refresh();
  }
  else if ([option isEqualToString:@"eqdsize"])
  {
    _window->setEqualizerDoubleSize(enabled);

    SkinEqualizerWindow *equalizer = _window->getEqualizerWindow();
    if (equalizer)
      equalizer->setDoubleSize(enabled ? _window->isDoubleSize() : false);
  }
  else if ([option isEqualToString:@"bifont"])
  {
    _window->getSkin()->getState()->skinFont = enabled;
    _window->refresh();
  }
  else if ([option isEqualToString:@"snap"])
  {
    _window->getSkin()->getState()->snap = enabled ? 1 : 0;

    /* the distance of the putting together of the windows is read again */
    if (_config)
    {
      int length = _config->getInt(SETTINGS_SECTION_PLAYER, "snaplen", 10);
      if (length < 0) length = 0;
      if (length > 100) length = 100;
      _window->getSkin()->getState()->snapLength = length;
    }
  }
  else if ([option isEqualToString:@"ttips"])
  {
    _window->setTooltips(enabled);
  }
  else if ([option isEqualToString:@"usecursors"])
  {
    _window->setCursors(enabled);
  }
  else if ([option isEqualToString:@"hilite"])
  {
    _window->setDimTitleBar(enabled);
  }
  else if ([option isEqualToString:@"clutterbar"])
  {
    _window->getSkin()->getState()->showClutterBar = enabled;
    _window->refresh();
  }
  else if ([option isEqualToString:@"dropaotfs"])
  {
    _dropAlwaysOnTop = enabled;
  }
}

/*
  The way the bands of the spectrum are drawn has changed: the settings
  are read and the picture of them is drawn again with them.
*/
- (void)preferencesDidSetVisualisationOptions
{
  if (!_window || !_config)
    return;

  SkinState *state = _window->getSkin()->getState();

  int mode = _config->getInt(SETTINGS_SECTION_PLAYER, "analysermode", state->analyserMode);
  if (mode < 0) mode = 0;
  if (mode > 2) mode = 1;
  state->analyserMode = mode;

  int fire = _config->getInt(SETTINGS_SECTION_PLAYER, "safire", 4);

  state->analyserStyle = fire & 3;
  state->oscilloscopeStyle = (fire >> 2) & 3;
  state->analyserWideBands = (fire >> 5) & 1;

  int falloff = _config->getInt(SETTINGS_SECTION_PLAYER, "safalloff", 2);
  if (falloff < 0) falloff = 0;
  if (falloff > 4) falloff = 4;
  state->analyserFalloff = falloff;

  state->analyserPeaks =
    _config->getBool(SETTINGS_SECTION_PLAYER, "sa_peaks", true) ? 1 : 0;

  int peakFalloff = _config->getInt(SETTINGS_SECTION_PLAYER, "sa_peak_falloff", 1);
  if (peakFalloff < 0) peakFalloff = 0;
  if (peakFalloff > 4) peakFalloff = 4;
  state->analyserPeakFalloff = peakFalloff;

  _window->refresh();
}

/*
  The way the list of the songs is written has changed: the settings are
  read and the list is written again with them.
*/
- (void)preferencesDidSetPlaylistOptions
{
  if (!_window || !_config)
    return;

  SkinState *state = _window->getSkin()->getState();

  int size = _config->getInt(SETTINGS_SECTION_PLAYER, "pe_fontsize", state->playlistFontSize);
  if (size < 6) size = 6;
  if (size > 36) size = 36;
  state->playlistFontSize = size;

  state->playlistCustomFont = _config->getBool(SETTINGS_SECTION_PLAYER, "custom_plfont", false) ? 1 : 0;

  _config->getString(SETTINGS_SECTION_PLAYER, "playlist_custom_font", state->playlistFontName,
                      (int)(sizeof(state->playlistFontName) / sizeof(state->playlistFontName[0])),
                      L"Arial");

  int scroll = _config->getInt(SETTINGS_SECTION_PLAYER, "plscrollsize", state->playlistScrollSize);
  if (scroll < 1) scroll = 1;
  if (scroll > 100) scroll = 100;
  state->playlistScrollSize = scroll;

  int direction = _config->getInt(SETTINGS_SECTION_PLAYER, "pe_direction", state->playlistDirection);
  if (direction < 0) direction = 0;
  if (direction > 2) direction = 0;
  state->playlistDirection = direction;

  state->playlistWheelDouble = _config->getBool(SETTINGS_SECTION_PLAYER, "plmw2xscroll", true) ? 1 : 0;

  /*
    The rate of the shuffle: the order of the songs changes a little when it
    is slow and a lot when it is fast.
  */
  int rate = _config->getInt(SETTINGS_SECTION_PLAYER, "shuffle_morph_rate", 50);
  if (rate < 0) rate = 0;
  if (rate > 50) rate = 50;
  _playback->setShuffleMorphRate(rate);

  _playback->setSortFilesByName(
      _config->getBool(SETTINGS_SECTION_PLAYER, "sort_files_by_name", false));

  SkinPlaylistWindow *playlist = _window->getPlaylistWindow();
  if (playlist)
  {
    playlist->applySettings();

    /*
      The window of the list of the songs is made another size freely,
      and not in the steps of the pieces of the skin, when the option of it is on.
    */
    playlist->setFreeSize(_config->getBool(SETTINGS_SECTION_PLAYER, "freesize", false));
  }

  _window->refresh();
}

/*
  The options of the window of the video are read out of the settings and
  put into the window of the video.
*/
- (void)loadVideoOptions
{
  if (!_config)
    return;

  _videoEnabled = _config->getBool(SETTINGS_SECTION_PLAYER, "video_enabled", true);
  _videoAutoOpen = _config->getBool(SETTINGS_SECTION_PLAYER, "video_autoopen", true);
  _videoAutoClose = _config->getBool(SETTINGS_SECTION_PLAYER, "video_autoclose", true);
  _videoStopClose = _config->getBool(SETTINGS_SECTION_PLAYER, "video_stopclose", true);
  _videoUpdateSize = _config->getBool(SETTINGS_SECTION_PLAYER, "video_updsize", false);
  bool videoAutoFullscreen = _config->getBool(SETTINGS_SECTION_PLAYER, "video_autofs", false);
  bool videoRemoveFullscreen = _config->getBool(SETTINGS_SECTION_PLAYER, "video_removefs", true);
  bool videoFlip = _config->getBool(SETTINGS_SECTION_PLAYER, "video_fliprgb", false);

  if (!_video)
    return;

  [_video setAutoOpen:_videoAutoOpen];
  [_video setAutoClose:_videoAutoClose];
  [_video setStopOnClose:_videoStopClose];
  [_video setUpdateSize:_videoUpdateSize];
  [_video setAutoFullscreen:videoAutoFullscreen];
  [_video setRemoveFullscreenOnStop:videoRemoveFullscreen];
  [_video setFlip:videoFlip];

  /*
    The place of the window of the video is the one it was when the player
    was closed.
  */
  int vx = _config->getInt(SETTINGS_SECTION_PLAYER, "video_x", -1);
  int vy = _config->getInt(SETTINGS_SECTION_PLAYER, "video_y", -1);

  if (vx >= 0 && vy >= 0)
  {
    NSRect frame = [_video frame];
    frame.origin.x = vx;
    frame.origin.y = vy;

    [_video setSavedFrame:frame];
  }
}

/*
  The sound of the player has changed: the settings are read and they are
  put into the engine of the player.
*/
- (void)preferencesDidSetPlaybackOptions
{
  if (!_playback || !_config)
    return;

  _playback->setForceMono(_config->getBool(SETTINGS_SECTION_PLAYER, "force_mono", false));

  int priority = _config->getInt(SETTINGS_SECTION_PLAYER, "thread_priority", 2);
  if (priority < 0) priority = 0;
  if (priority > 2) priority = 2;
  _playback->setThreadPriority(priority);

  /*
    The gain of the song is the one that is in the tags of the file.
  */
  _playback->setReplayGain(_config->getBool(SETTINGS_SECTION_PLAYER, "replaygain", false));

  int source = _config->getInt(SETTINGS_SECTION_PLAYER, "replaygain_source", 0);
  if (source < 0) source = 0;
  if (source > 1) source = 0;
  _playback->setReplayGainSource(source);

  _playback->setReplayGainPreferredOnly(
      _config->getBool(SETTINGS_SECTION_PLAYER, "replaygain_preferred_only", false));

  _playback->setReplayGainNonRgGain(
      _config->getInt(SETTINGS_SECTION_PLAYER, "replaygain_non_rg_gain", 0) / 1000.0f);

  _playback->setReplayGainPreamp(
      _config->getInt(SETTINGS_SECTION_PLAYER, "replaygain_preamp", 0) / 1000.0f);

  /* the gain of the song that plays is worked out again */
  Playlist *list = _playback->getPlaylist();
  if (list && list->getCurrent() >= 0)
    _playback->updateReplayGain(list->getFile(list->getCurrent()));
}

/*
  The way the names of the songs are written has changed: the settings are
  read and the names of the songs of the list are written again with them.
*/
- (void)preferencesDidSetFileTypesOptions
{
  [self loadEnqueueOnDoubleClick];
}

- (void)preferencesDidSetTitleOptions
{
  if (!_playback || !_config)
    return;

  _playback->setAdvancedTitleFormat(
      _config->getBool(SETTINGS_SECTION_PLAYER, "advanced_title_format", false));

  _playback->setTitleFormat(
      _config->getText(SETTINGS_SECTION_PLAYER, "title_format", "%artist% - %title%"));

  int reading = _config->getInt(SETTINGS_SECTION_PLAYER, "metadata_reading", 3);
  if (reading < 0) reading = 0;
  if (reading > 3) reading = 3;
  _playback->setMetadataReading(reading);

  _playback->setConvertUnderscores(
      _config->getBool(SETTINGS_SECTION_PLAYER, "convert_underscores", false));

  _playback->setConvertPercent20(
      _config->getBool(SETTINGS_SECTION_PLAYER, "convert_percent20", false));

  /* the names of the songs of the list are written again */
  if (_window)
    _window->getPlaylistWindow()->rebuildAllTitles();
}

/*
  The options of the network are read out of the settings and put into the
  network of the player.
*/
- (void)loadNetworkOptions
{
  if (!_config)
    return;

  /* the player is in the network or it is not */
  int mode = _config->getInt(SETTINGS_SECTION_NETWORK, "inetmode", 0);
  if (mode < 0) mode = 0;
  if (mode > 2) mode = 2;
  NetworkSetInternetMode(mode);

  /* the place of the network that the songs come through */
  wchar_t wide[256];
  _config->getString(SETTINGS_SECTION_NETWORK, "proxy", wide,
                      (int)(sizeof(wide) / sizeof(wide[0])), L"");
  NetworkSetProxy(wide);

  /* the window of the player is not in front when the player is in the
     background */
  _dropAlwaysOnTop = _config->getBool(SETTINGS_SECTION_PLAYER, "dropaotfs", true);
}

/*
  The player looks for a version of itself that is newer.
*/
- (void)checkForNewVersion
{
  if (!_config)
    return;

  /* the player does not look for a version of itself that is newer */
  if (!_config->getBool(SETTINGS_SECTION_NETWORK, "newverchk", true))
    return;

  /* the player is not in the network, so the place cannot be reached */
  if (!NetworkIsAvailable())
    return;

  std::wstring url = L"http://client.winamp.com/update/latest-version.php?v=" +
                      std::wstring(kPlayerVersion);

  NetworkFetchText(url.c_str(), VersionChecked, nullptr);
}

/*
  The options of the network have changed: the player is in the network
  or it is not, the place of the network that the songs come through,
  and the looking for a version of the player that is newer.
*/
- (void)preferencesDidSetNetworkOptions
{
  if (!_config)
    return;

  /* the player is in the network or it is not */
  int mode = _config->getInt(SETTINGS_SECTION_NETWORK, "inetmode", 0);
  if (mode < 0) mode = 0;
  if (mode > 2) mode = 2;
  NetworkSetInternetMode(mode);

  /* the place of the network that the songs come through */
  wchar_t wide[256];
  _config->getString(SETTINGS_SECTION_NETWORK, "proxy", wide,
                      (int)(sizeof(wide) / sizeof(wide[0])), L"");
  NetworkSetProxy(wide);
}

/*
  The switch of the files that are opened with a double click is read out of
  the settings.
*/
- (void)loadEnqueueOnDoubleClick
{
  if (!_config)
    return;

  _enqueueOnDoubleClick = _config->getBool(SETTINGS_SECTION_PLAYER, "enqueue_on_double_click", true);
}

/*
  The options of the window of the video have changed.
*/
- (void)preferencesDidSetVideoOptions
{
  [self loadVideoOptions];

  /* the video is not wanted, so the window of it goes away */
  if (!_videoEnabled && _video)
  {
    [_video closeVideo];
    _video = nil;
  }
}

/*
  The folder the plugins of the player are in.
*/
- (NSString *)preferencesPluginDirectory
{
  return [NSString stringWithUTF8String:g_pluginDir];
}

/*
  The plugin of the input or the plugin of the output is told to show its
  own window.
*/
- (void)preferencesDidConfigurePlugin:(NSString *)plugin
{
  if (!_playback || !plugin)
    return;

  if ([plugin isEqualToString:@"input"])
    _playback->configureInputPlugin();
  else if ([plugin isEqualToString:@"output"])
    _playback->configureOutputPlugin();
  else if ([plugin isEqualToString:@"dsp"])
  {
    DspPlugin *dsp = _playback->getDspPlugin();
    if (dsp)
      dsp->configure();
  }
}

/*
  The plugin of the input or the plugin of the output is told to show its
  own window of information about it.
*/
- (void)preferencesDidShowPluginAbout:(NSString *)plugin
{
  if (!_playback || !plugin)
    return;

  if ([plugin isEqualToString:@"input"])
    _playback->aboutInputPlugin();
  else if ([plugin isEqualToString:@"output"])
    _playback->aboutOutputPlugin();
}

/*
  The plugin of the sound effects that is chosen changes the sound of the
  song.
*/
- (void)preferencesDidSetDspPlugin:(NSString *)file
{
  if (!_playback)
    return;

  if (!file || [file isEqualToString:@"None"])
  {
    _playback->setDspPlugin(L"", 0);
    return;
  }

  _playback->setDspPlugin([self wideFromString:file], 0);
}

/*
  The libraries of the sound effects that are in the folder of the plugins.
*/
- (NSArray *)preferencesDspPluginNames
{
  NSMutableArray *names = [NSMutableArray array];

  if (!_playback)
    return names;

  std::vector<std::string> files = _playback->listDspPlugins();

  for (size_t i = 0; i < files.size(); i++)
    [names addObject:NSStringFromUtf8(files[i])];

  return names;
}

/*
  The presets of the equalizer are loaded, saved and taken out.
*/
- (void)loadPreset:(id)sender
{
  if (!_window)
    return;

  NSMenuItem *item = (NSMenuItem *)sender;
  NSString *name = [item representedObject];
  if (!name)
    return;

  _window->getEqualizerWindow()->loadPreset([self wideFromString:name]);
}

- (void)loadDefaultPreset:(id)sender
{
  if (!_window)
    return;

  /*
    The preset of the default is the one that is in the file.  When it is
    not there, the bands go back to the middle, the same way there too.
  */
  if (!_window->getEqualizerWindow()->loadPreset(L"Default"))
  {
    Equalizer *equalizer = _playback ? _playback->getEqualizer() : nullptr;
    if (equalizer)
      equalizer->reset();
  }

  _window->getEqualizerWindow()->refresh();
}

- (void)savePresetAs:(id)sender
{
  if (!_window)
    return;

  NSAlert *alert = [[NSAlert alloc] init];
  [alert setMessageText:@"Save the preset of the equalizer"];
  [alert addButtonWithTitle:@"Save"];
  [alert addButtonWithTitle:@"Cancel"];

  NSTextField *field = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 220, 24)];
  [field setStringValue:@"Preset"];
  [alert setAccessoryView:field];

  if ([alert runModal] != NSAlertFirstButtonReturn)
    return;

  NSString *name = [field stringValue];
  if (!name.length)
    return;

  _window->getEqualizerWindow()->savePreset([self wideFromString:name]);
}

- (void)saveDefaultPreset:(id)sender
{
  if (!_window)
    return;

  /* the preset of the default is written into the file.*/
  _window->getEqualizerWindow()->savePreset(L"Default");
}

- (void)deletePreset:(id)sender
{
  if (!_window)
    return;

  NSMenuItem *item = (NSMenuItem *)sender;
  NSString *name = [item representedObject];
  if (!name)
    return;

  _window->getEqualizerWindow()->deletePreset([self wideFromString:name]);
}

/*
  The bands of the equalizer are read out of a file of the client of
  windows.
*/
- (void)loadFromFile:(id)sender
{
  if (!_window)
    return;

  NSOpenPanel *panel = [NSOpenPanel openPanel];
  [panel setCanChooseFiles:YES];
  [panel setCanChooseDirectories:NO];
  [panel setAllowsMultipleSelection:NO];
  UTType *kind = [UTType typeWithFilenameExtension:@"eqf"];
  [panel setAllowedContentTypes:kind ? @[kind] : @[]];

  if ([panel runModal] != NSModalResponseOK)
    return;

  NSString *file = [[panel URLs] firstObject].path;
  if (!file)
    return;

  if (!_window->getEqualizerWindow()->loadFromFile([self wideFromString:file]))
  {
    NSAlert *alert = [[NSAlert alloc] init];
    [alert setMessageText:@"The file is not a file of the equalizer of Winamp."];
    [alert addButtonWithTitle:@"OK"];
    [alert runModal];
  }
}

/*
  The bands of the equalizer are written into a file of the client of
  windows.
*/
- (void)saveToFile:(id)sender
{
  if (!_window)
    return;

  NSSavePanel *panel = [NSSavePanel savePanel];
  UTType *kind = [UTType typeWithFilenameExtension:@"eqf"];
  [panel setAllowedContentTypes:kind ? @[kind] : @[]];
  [panel setNameFieldStringValue:@"Equalizer.eqf"];

  if ([panel runModal] != NSModalResponseOK)
    return;

  NSString *file = panel.URL.path;
  if (!file)
    return;

  _window->getEqualizerWindow()->saveToFile([self wideFromString:file]);
}

/* The preset of the song that plays is written into the file of the songs. */
- (void)saveSongPreset:(id)sender
{
  if (!_window)
    return;

  _window->getEqualizerWindow()->saveSongPreset();
}

/*
  The preset of the song that plays is taken out of the file of the songs.
*/
- (void)deleteSongPreset:(id)sender
{
  if (!_window)
    return;

  _window->getEqualizerWindow()->deleteSongPreset();
}

/*
  The text of the system is turned into the wide text of the port.
*/
- (const wchar_t *)wideFromString:(NSString *)text
{
  static std::wstring wide;
  wide = WinampWideFromString(text);

  return wide.c_str();
}

/*
  Two songs are the same when the paths of them are the same.  The paths
  of macOS do not mind the case of the letters.
*/
static bool SameSong(const std::wstring &one, const std::wstring &other)
{
  if (one.size() != other.size())
    return false;

  for (size_t at = 0; at < one.size(); at++)
  {
    if (towlower(one[at]) != towlower(other[at]))
      return false;
  }

  return true;
}

/*
  The songs that macOS opens with the player are put in the list of the
  songs and played.
*/
- (void)application:(NSApplication *)application openFiles:(NSArray<NSString *> *)filenames
{
  if (!_playback || !filenames || !filenames.count)
    return;

  std::vector<std::wstring> songs;

  for (NSString *name in filenames)
  {
    std::wstring wide = WinampWideFromString(name);
    if (wide.empty())
      continue;

    /* a shortcut of the finder is the file that it points at */
    wide = ResolveShortcut(wide);

    if (!IsSongFile(wide))
      continue;

    /*
      The songs that were named on the command line are already in the
      list of the songs, so they are not put in it again.
    */
    bool fromTheCommandLine = false;
    for (size_t at = 0; at < _songsFromTheCommandLine.size(); at++)
    {
      if (!SameSong(wide, _songsFromTheCommandLine[at]))
        continue;

      _songsFromTheCommandLine.erase(_songsFromTheCommandLine.begin() + at);
      fromTheCommandLine = true;
      break;
    }

    if (fromTheCommandLine)
      continue;

    songs.push_back(wide);
  }

  if (songs.empty())
    return;

  /*
    The songs that are opened by double click are put in the list of the
    songs, or they replace it, when the switch of the enqueue is off.
  */
  if (!_enqueueOnDoubleClick)
  {
    _playback->stop();
    _playback->getPlaylist()->clear();
  }

  std::vector<const wchar_t *> files;
  files.reserve(songs.size());
  for (size_t at = 0; at < songs.size(); at++)
    files.push_back(songs[at].c_str());

  /* the songs are put in the list of the songs */
  int before = _playback->getPlaylist()->getCount();
  _playback->addFiles(&files[0], (int)files.size());

  if (_window)
    _window->getPlaylistWindow()->songsChanged();

  /* the first of the songs plays */
  if (_playback->getPlaylist()->getCount() > before)
    _playback->playFile(before);
}

/*
  The window of the player comes back when the icon of it in the dock is
  clicked, when the close button is pressed with the shift key held down.
*/
- (BOOL)applicationShouldHandleReopen:(NSApplication *)sender hasVisibleWindows:(BOOL)visible
{
  if (_window && _window->isHidden())
  {
    _window->setHidden(false);
    return YES;
  }

  return NO;
}

/*
  The player comes to the front: the window of it is in front of the other
  windows again.
*/
- (void)applicationDidBecomeActive:(NSNotification *)notification
{
  if (_window)
    _window->setDroppedInBackground(false);
}

/*
  The player is in the background, so the window of it is not in front of
  the other windows.
*/
- (void)applicationDidResignActive:(NSNotification *)notification
{
  if (_window && _dropAlwaysOnTop)
    _window->setDroppedInBackground(true);
}

- (void)applicationWillTerminate:(NSNotification *)notification
{
  /* the settings of the player are written into the file of them */
  if (_saveSettings && _config && _window)
  {
    /* the skin that is in use is the one that is kept */
    SaveSettings(*_config, _window, _playback, SkinToKeep(_window).c_str());

    /*
      The place of the window of the video is written.
    */
    if (_video && [_video isVisible])
    {
      NSRect frame = [_video frame];

      _config->setInt(SETTINGS_SECTION_PLAYER, "video_x", (int)frame.origin.x);
      _config->setInt(SETTINGS_SECTION_PLAYER, "video_y", (int)frame.origin.y);
    }

    _config->save();
  }

  /*
    The list of the songs is written into the file of it.
  */
  if (_saveSettings && _window)
  {
    std::wstring path = PlaylistFilePath();

    if (!path.empty())
      _window->getPlaylistWindow()->saveToFile(path.c_str());
  }

  if (_playback)
    _playback->shutdown();
}

@end

/* ------------------------------------------------------------------ */
/* The program                                                         */
/* ------------------------------------------------------------------ */

int main(int argc, char **argv)
{
  @autoreleasepool
  {
    /*
      The letters of the language of the user are used by the functions of
      the system, for the wide text of the player is turned into the
      letters of it when it is written with them.
    */
    setlocale(LC_CTYPE, "");

    /*
      The places of the plugins and of the skin of the player are found
      before anything else, for they are needed by the command line.
    */
    InitResourcePaths();

    NSApplication *app = [NSApplication sharedApplication];
    [app setActivationPolicy:NSApplicationActivationPolicyRegular];
    [app finishLaunching];

    InstallMenu();

    /*
      The settings of the player are read out of the file of them.  The skin
      that is in the file is the one the player uses when the command line
      does not name one.
    */
    Config config;
    config.open();

    char skinFromSettings[1024];
    {
      wchar_t wide[1024];
      config.getString(SETTINGS_SECTION_PLAYER, "skin", wide, 1024, L"");
      ConfigUTF8FromWide(wide, skinFromSettings, sizeof(skinFromSettings));
    }

    Options options;
    ParseOptions(argc, argv, &options, skinFromSettings);

    /*
      A skin that comes as an archive is unpacked into a directory of its
      own, and the skin is read out of it.
    */
    if (options.archive)
    {
      char path[1024];
      const char *skins = NSTemporaryDirectory().UTF8String;

      if (!SkinArchive::UnpackToSkinDirectory(options.archive, skins, path, sizeof(path)))
      {
        printf("cannot unpack the skin of %s\n", options.archive);
        return 1;
      }

      printf("skin: %s\n", path);
      fflush(stdout);

      std::wstring wide = WinampWideFromString([NSString stringWithUTF8String:path]);
      size_t at = 0;
      for (; at < wide.size() && at < sizeof(options.skinDirectory) / sizeof(*options.skinDirectory) - 1; at++)
        options.skinDirectory[at] = wide[at];
      options.skinDirectory[at] = 0;
    }
    else
    {
      printf("skin: %ls\n", options.skinDirectory);
      fflush(stdout);
    }

    /* the skin that is built into the player is the fallback */
    wchar_t builtin[1024];
    {
      std::wstring wide = WideFromUtf8(g_builtinSkin);
      size_t at = 0;
      for (; wide[at] && at < sizeof(builtin) / sizeof(*builtin) - 1; at++)
        builtin[at] = wide[at];
      builtin[at] = 0;
    }

    SkinWindow window;
    if (!window.create(options.skinDirectory, builtin))
    {
      printf("cannot load the skin of %ls\n", options.skinDirectory);
      return 1;
    }

    /* the engine that plays the songs */
    Playback playback;
    {
      wchar_t directory[1024];
      std::wstring wide = WideFromUtf8(g_pluginDir);
      size_t at = 0;
      for (; wide[at] && at < sizeof(directory) / sizeof(*directory) - 1; at++)
        directory[at] = wide[at];
      directory[at] = 0;

      playback.setPluginDirectory(directory);
    }

    /*
      The plugins that read the songs and write the sound are the ones that
      are chosen in the preferences.
    */
    {
      wchar_t wide[256];

      wide[0] = 0;
      config.getString(SETTINGS_SECTION_PLAYER, "inputplugin", wide, 256, L"");
      playback.setInputPlugin(wide);

      wide[0] = 0;
      config.getString(SETTINGS_SECTION_PLAYER, "outputplugin", wide, 256, L"");
      playback.setOutputPlugin(wide);
    }

    /*
      The plugin of the sound effects is the one that is chosen in the
      preferences.
    */
    {
      wchar_t wide[256];

      wide[0] = 0;
      config.getString(SETTINGS_SECTION_PLAYER, "dspplugin", wide, 256, L"");
      if (wide[0])
        playback.setDspPlugin(wide, 0);
    }

    window.setPlayback(&playback);

    /* the plugins of the player have their own windows, the window of the
       player is the father of them */
    playback.setMainWindow((HWND)window.hwnd);

    /*
      The presets of the equalizer are kept in the file of them, in the
      directory of the settings of the player.
    */
    EqPresets presets;
    {
      /* the file of the presets is in the directory of the settings */
      std::wstring directory = ConfigDirectory();

      presets.setDirectory(directory.c_str());
    }
    window.setEqualizerPresets(&presets);
    playback.setEqualizerPresets(&presets);

    /*
      The bookmarks of the player are kept in a file of their own, in the
      directory of the settings of the player.
    */
    Bookmarks bookmarks;
    {
      /* the file of the bookmarks is in the directory of the settings */
      std::wstring directory = ConfigDirectory();

      bookmarks.setDirectory(directory.c_str());
    }
    window.setBookmarks(&bookmarks);

    /* the settings of the player are put into the window and the engine */
    LoadSettings(config, &window, &playback);

    /*
      The place and the size of the windows of the list of the songs and of
      the equalizer are the ones they were when the player was closed.
    */
    {
      int px = config.getInt(SETTINGS_SECTION_PLAYLIST, "x", -1);
      int py = config.getInt(SETTINGS_SECTION_PLAYLIST, "y", -1);
      int pw = config.getInt(SETTINGS_SECTION_PLAYLIST, "width", 0);
      int ph = config.getInt(SETTINGS_SECTION_PLAYLIST, "height", 0);
      bool pshaded = config.getBool(SETTINGS_SECTION_PLAYLIST, "shaded", false);
      bool popen = config.getBool(SETTINGS_SECTION_PLAYLIST, "open", false);

      window.setSavedPlaylistState(px, py, pw, ph, pshaded, popen);

      int ex = config.getInt(SETTINGS_SECTION_EQUALIZER, "x", -1);
      int ey = config.getInt(SETTINGS_SECTION_EQUALIZER, "y", -1);
      int ew = config.getInt(SETTINGS_SECTION_EQUALIZER, "width", 0);
      int eh = config.getInt(SETTINGS_SECTION_EQUALIZER, "height", 0);
      bool eshaded = config.getBool(SETTINGS_SECTION_EQUALIZER, "shaded", false);
      bool eopen = config.getBool(SETTINGS_SECTION_EQUALIZER, "open", false);

      window.setSavedEqualizerState(ex, ey, ew, eh, eshaded, eopen);
    }

    /*
      The directory of the skins that are installed is kept, for the skin of
      the player can be another one when the switch of the random skin is
      on.
    */
    {
      wchar_t wide[1024];
      config.getString(SETTINGS_SECTION_PLAYER, "skinsdirectory", wide, 1024, L"");

      if (!wide[0])
      {
        /* the skins are in a directory of their own, in the directory of
           the settings of the player */
        std::wstring directory;
        const wchar_t *path = Config::getPath();
        if (path)
        {
          for (const wchar_t *at = path; *at; at++)
          {
            if (*at == L'/' || *at == L'\\')
              directory.clear();
            else
              directory += *at;
          }
        }

        directory += L"/skins";

        size_t at = 0;
        for (; at < sizeof(wide) / sizeof(wide[0]) - 1 && directory[at]; at++)
          wide[at] = directory[at];
        wide[at] = 0;
      }

      window.setSkinsDirectory(wide);
    }

    window.setRandomSkin(config.getBool(SETTINGS_SECTION_PLAYER, "randomskin", false));
    window.setOldSchoolPlaylistButtons(config.getBool(SETTINGS_SECTION_PLAYER, "oldschoolbuttons", false));

    /*
      The plugin of the visualiser that was used the last time is taken up
      again.
    */
    {
      wchar_t plugin[512];
      config.getString(SETTINGS_SECTION_PLAYER, "vis_plugin", plugin, 512, L"");

      if (plugin[0])
        window.setVisPlugin(plugin);
    }

    /* the player lets the plugins go before the process ends */
    WinampDelegate *delegate = [[WinampDelegate alloc] init];
    [delegate setPlayback:&playback];
    [delegate setWindow:&window];
    [delegate setConfig:&config];
    [delegate setBookmarks:&bookmarks];
    [delegate setSaveSettings:!options.snapshot];
    [delegate loadVideoOptions];
    [delegate loadEnqueueOnDoubleClick];
    [delegate loadNetworkOptions];

    /*
      The player looks for a version of itself that is newer.  The looking is done in
      the background, for it does not hold up the player.
    */
    [delegate checkForNewVersion];
    app.delegate = delegate;

    /*
      The windows of the list of the songs and of the equalizer are
      opened when they were open when the player was closed.
    */
    if (window.shouldOpenPlaylist())
    {
      window.clearSavedPlaylistState();
      window.openPlaylist();
    }

    if (window.shouldOpenEqualizer())
    {
      window.clearSavedEqualizerState();
      window.openEqualizer();
    }

    /*
      The keys of the sound of the system are the hotkeys of the player.
    */
    WinampMediaKeys *mediaKeys = [[WinampMediaKeys alloc] initWithTarget:delegate
                                                                  action:@selector(mediaKey:)];
    [mediaKeys install];

    /* the listener of the keys is kept as long as the player lives */
    [delegate setMediaKeys:mediaKeys];

    /* the actions of the player are done by the object that has the window */
    window.setOnAction(OnPlayerAction, (__bridge void *)delegate);

    /* the windows of the player are in the menu */
    {
      NSMenu *menu = SkinCreateAppMenu(&window);

      /* the menus are put into the bar in the order they were made in */
      SkinInstallAppMenu(NSApp.mainMenu, menu);
    }

    printf("the window of the player is up\n");
    fflush(stdout);

    /* the windows of the equalizer and of the playlist are opened */
    if (options.equalizer)
      window.openEqualizer();
    if (options.playlist)
      window.openPlaylist();

    /* the window of the player is rolled up into a bar */
    if (options.shade && !window.getSkin()->isShaded())
      window.toggleShade();

    /*
      The list of the songs of the last run is read.
    */
    if (!options.snapshot)
    {
      std::wstring path = PlaylistFilePath();

      if (!path.empty())
        window.getPlaylistWindow()->loadFromFile(path.c_str());
    }

    /* the window of the player is twice the size */
    if (options.doubleSize)
      window.setDoubleSize(true);

    /*
      The songs that were named on the command line are put in the list of
      the songs, and the first of them plays.
    */
    if (!options.songs.empty())
    {
      std::vector<std::wstring> wideSongs;
      std::vector<const wchar_t *> files;

      wideSongs.reserve(options.songs.size());

      for (size_t at = 0; at < options.songs.size(); at++)
      {
        /*
          A shortcut of the finder is the file that it points at, and macOS
          gives the song of the shortcut in the event of opening the files,
          so the way of the song is the one of the file of it.
        */
        std::wstring wide = ResolveShortcut(WideFromUtf8(options.songs[at].c_str()));
        if (wide.empty())
          continue;

        wideSongs.push_back(wide);
      }

      files.reserve(wideSongs.size());
      for (size_t at = 0; at < wideSongs.size(); at++)
        files.push_back(wideSongs[at].c_str());

      if (!files.empty())
      {
        int before = playback.getPlaylist()->getCount();
        playback.addFiles(&files[0], (int)files.size());

        if (playback.getPlaylist()->getCount() > before)
        {
          if (options.snapshot)
          {
            /* the picture is taken without the song playing, but the song is
               the one that is shown */
            playback.getPlaylist()->setCurrent(before);
          }
          else
          {
            /* the first of the songs that were named on the command line plays */
            playback.playFile(before);
          }
        }
      }

      /* macOS gives the songs again in the event of opening the files */
      [delegate noteSongsFromTheCommandLine:wideSongs];
    }

    /*
      The picture of the player is shown when it starts, when the option of
      it is on.
    */
    if (!options.snapshot && config.getBool(SETTINGS_SECTION_PLAYER, "splash", false))
      ShowSplashScreen(&window, 2000);

    Wasabi::Std::Wnd::activateApp();

    /*
      The window is drawn again while the song is playing, so that the time
      of the song and the place in it are shown.  The timer is in the event
      loop of the application, so the window is drawn on the thread that
      owns it.
    */
    {
      SkinWindow *win = &window;
      Playback *play = &playback;
      WinampDelegate *del = delegate;
      [NSTimer scheduledTimerWithTimeInterval:0.1
                                       repeats:YES
                                         block:^(NSTimer *timer) {
        /* the song that is over stops the player */
        play->songEnded();
        win->tick();

        /* the picture of the song that plays is shown in the window of the video */
        [del updateVideo];
      }];

      /*
        The analyser of the window is drawn again much more often than the
        rest of the window.
      */
      [NSTimer scheduledTimerWithTimeInterval:1.0 / 30.0
                                       repeats:YES
                                         block:^(NSTimer *timer) {
        win->updateSpectrum();
      }];
    }

    /*
      The picture of the window is taken from the event loop, so that the
      window has painted itself before.
    */
    if (options.snapshot)
    {
      /* the window is remembered, so that the picture can be taken */
      SkinWindow *win = &window;
      WinampDelegate *del = delegate;
      const char *picture = options.picture ? options.picture : "winamp.png";


      Playback *play = &playback;
      Config *settings = &config;

      [NSTimer scheduledTimerWithTimeInterval:1.0
                                       repeats:NO
                                         block:^(NSTimer *timer) {

        bool ok = win->snapshot(picture);

        /* the windows of the equalizer and of the playlist are pictured
           as well, when they are open */
        if (win->isEqualizerOpen())
        {
          char path[1200];
          snprintf(path, sizeof(path), "%s.equalizer.png", picture);
          ok = win->getEqualizerWindow()->snapshot(path) && ok;
        }

        if (win->isPlaylistOpen())
        {
          char path[1200];
          snprintf(path, sizeof(path), "%s.playlist.png", picture);
          ok = win->getPlaylistWindow()->snapshot(path) && ok;
        }

        /*
          The window of the preferences is opened and pictured after a
          little while, so that it has the time to be drawn.
        */
        if (options.fileInfo)
        {
          NSWindow *info = win->showFileInfo();
          if (info)
          {
            char path[1200];
            snprintf(path, sizeof(path), "%s.fileinfo.png", picture);
            ok = SnapshotView([info contentView], path) && ok;
          }
        }

        if (options.artwork)
        {
          /* the song that plays is the one whose artwork is shown */
          Playlist *songs = play->getPlaylist();
          int current = songs ? songs->getCurrent() : -1;

          if (current >= 0)
          {
            const wchar_t *file = songs->getFile(current);
            NSWindow *editor = WinampShowArtwork(file);
            if (editor)
            {
              char path[1200];
              snprintf(path, sizeof(path), "%s.artwork.png", picture);
              ok = SnapshotView([editor contentView], path) && ok;
            }
          }
        }

        if (options.metadata)
        {
          /* the song that plays is chosen, so that its names are shown */
          Playlist *songs = play->getPlaylist();
          if (songs)
          {
            songs->selectNone();
            songs->select(songs->getCurrent(), false);
          }

          NSWindow *editor = WinampShowMetadata(win);
          if (editor)
          {
            char path[1200];
            snprintf(path, sizeof(path), "%s.metadata.png", picture);
            ok = SnapshotView([editor contentView], path) && ok;
          }
        }

        if (options.about)
        {
          NSWindow *about = WinampShowAbout(win, settings);
          if (about)
          {
            /* the window is given a little while to draw itself */
            [[NSRunLoop currentRunLoop] runUntilDate:
                [NSDate dateWithTimeIntervalSinceNow:0.2]];

            char path[1200];
            snprintf(path, sizeof(path), "%s.about.png", picture);
            ok = SnapshotView([about contentView], path) && ok;
          }
        }

        if (options.bookmarks)
        {
          NSWindow *bookmarks = WinampShowBookmarks(win, [del bookmarks]);
          if (bookmarks)
          {
            /* the window is given a little while to draw itself */
            [[NSRunLoop currentRunLoop] runUntilDate:
                [NSDate dateWithTimeIntervalSinceNow:0.2]];

            char path[1200];
            snprintf(path, sizeof(path), "%s.bookmarks.png", picture);
            ok = SnapshotView([bookmarks contentView], path) && ok;
          }
        }

        if (options.openLocation)
        {
          std::wstring place;
          NSWindow *location = WinampCreateLocationWindow(settings, &place);
          if (location)
          {
            char path[1200];
            snprintf(path, sizeof(path), "%s.openlocation.png", picture);
            ok = SnapshotView([location contentView], path) && ok;
          }
        }

        if (options.preferences)
        {
          NSWindow *preferences = WinampShowPreferences(win, settings, del,
                                                         @(options.preferences));
          if (preferences)
          {
            char path[1200];
            snprintf(path, sizeof(path), "%s.preferences.png", picture);

            /* the window of the options is the one that is pictured */
            ok = SnapshotView([preferences contentView], path) && ok;
          }
        }

        printf("snapshot: %s\n", ok ? "ok" : "failed");
        fflush(stdout);

        /* the sound card and the threads of the plugins are let go */
        play->shutdown();

        exit(ok ? 0 : 1);
      }];
    }

    [app run];

    return 0;
  }
}
