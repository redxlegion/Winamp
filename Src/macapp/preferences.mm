/*
  The preferences of the player.

  These are the options that the client of windows has in the window of
  its preferences: the options of the player itself and the skins that
  are installed.  The window is drawn by the system, the same way the
  windows of the system are drawn on macOS.
*/

#include "preferences.h"

#include <algorithm>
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

#include "../Winamp/config/config.h"
#include "../Winamp/playback/playback.h"
#include "../Winamp/config/settings.h"
#include "../Winamp/skin/skin.h"
#include "../Winamp/skin/skin_files.h"
#include "../Winamp/skin/skin_window.h"
#include "../Winamp/text.h"
#include "../Winamp/apple_text.h"

/* the name of the option that says that the window is in front */
static NSString *const kOptionAlwaysOnTop = @"alwaysontop";
static NSString *const kOptionDoubleSize = @"dsize";
static NSString *const kOptionTimeLeft = @"timeleft";
static NSString *const kOptionShuffle = @"shuffle";
static NSString *const kOptionRepeat = @"repeat";
static NSString *const kOptionOldSchoolButtons = @"oldschoolbuttons";
static NSString *const kOptionRandomSkin = @"randomskin";
static NSString *const kOptionSongNumber = @"dotitlenum";
static NSString *const kOptionSkinFont = @"bifont";
static NSString *const kOptionManualAdvance = @"pladv";
static NSString *const kOptionEqualizerDoubleSize = @"eqdsize";
static NSString *const kOptionSnap = @"snap";
static NSString *const kOptionTooltips = @"ttips";
static NSString *const kOptionSkinnedCursors = @"usecursors";
static NSString *const kOptionDimTitleBar = @"hilite";
static NSString *const kOptionClutterBar = @"clutterbar";
static NSString *const kOptionDropAlwaysOnTop = @"dropaotfs";
static NSString *const kOptionFreeSize = @"freesize";

/* the network of the player */
static NSString *const kOptionInternetMode = @"inetmode";
static NSString *const kOptionProxy = @"proxy";
static NSString *const kOptionCheckForUpdates = @"newverchk";

/* the directory the skins are in */
static NSString *const kOptionSkinsDirectory = @"skinsdirectory";

/* the plugins of the player that read the songs and write the sound */
static NSString *const kOptionInputPlugin = @"inputplugin";
static NSString *const kOptionOutputPlugin = @"outputplugin";

/*
  The size of the page of the options, and the width of the list of the
  pages that is on the left of them.  The window is at least this big,
  so that nothing of the pages is ever cut off.  The controls of the
  pages were made for a page that was shorter: they are moved up when
  the page is made, so that they sit at the top of it.
*/
#define kPreferencesPageWidth 500
#define kPreferencesPageHeight 440
#define kPreferencesDesignHeight 390
#define kPreferencesSidebarWidth 170
#define kPreferencesWidth (kPreferencesSidebarWidth + kPreferencesPageWidth)
#define kPreferencesHeight kPreferencesPageHeight

/*
  The window of the preferences.  It holds the controls of the pages, so
  that the values of them can be put into the controls and taken out of them
  again.
*/
@interface WinampPreferencesWindow : NSWindow <NSTableViewDataSource, NSTableViewDelegate>
{
  SkinWindow *skinPlayer;
  Config *skinConfig;
  id<WinampPreferencesDelegate> preferencesDelegate;

  /* the list of the pages on the left and the page that is shown */
  NSTableView *pageList;
  NSView *pageArea;
  NSMutableArray *pageNames;
  NSMutableArray *pageIds;
  NSMutableArray *pageViews;
  NSInteger shownPageIndex;

  /* the page of the player */
  NSButton *alwaysOnTop;
  NSButton *doubleSize;
  NSButton *timeLeft;
  NSButton *shuffle;
  NSButton *repeat;

  /* the buttons of the bottom of the list work with a single click */
  NSButton *oldSchoolButtons;

  /* the page of the skins */
  NSTableView *skinList;
  NSButton *randomSkin;
  NSButton *songNumber;
  NSButton *manualAdvance;
  NSButton *equalizerDoubleSize;

  /* the page of the visualiser */
  NSButton *analyserModeButtons[3];
  NSButton *analyserStyleButtons[3];
  NSButton *analyserWidthButtons[2];
  NSButton *oscilloscopeStyleButtons[3];
  NSButton *analyserPeaksButton;
  NSSlider *analyserFalloffSlider;
  NSSlider *analyserPeakFalloffSlider;
  NSPopUpButton *visPluginButton;
  NSMutableArray *visPluginNames;
  NSButton *skinFont;
  NSButton *noMouseWheel;
  NSButton *recycleBin;
  NSButton *numbersInPlaylist;
  NSButton *zeroPadNumbers;
  NSButton *splashScreen;

  /* the bar of the title of the windows is dimmed when they are not in
     front, and the bar of the buttons at the left of the window of the
     player is shown */
  NSButton *dimTitleBar;
  NSButton *showClutterBar;

  /* the player comes to the front when files are dropped on it */
  NSButton *dropAlwaysOnTop;

  /* the page of the network */
  NSPopUpButton *internetMode;
  NSTextField *proxyField;
  NSButton *checkForUpdates;

  NSTextView *skinInformation;
  NSString *skinsDirectory;

  /* the place the skins are looked for in, shown in the page of them */
  NSTextField *skinsDirectoryField;

  /* the page of the list of the songs */
  NSSlider *shuffleMorphRate;
  NSButton *sortFilesByName;
  NSTextField *playlistFontSize;
  NSButton *playlistCustomFont;
  NSTextField *playlistFontName;
  NSPopUpButton *playlistDirection;
  NSTextField *playlistScrollSize;
  NSButton *playlistWheelDouble;
  NSButton *playlistFreeSize;

  /* the page of the plugins */
  NSPopUpButton *inputPlugin;
  NSPopUpButton *outputPlugin;
  NSPopUpButton *dspPlugin;
  NSButton *snapWindows;
  NSTextField *snapLength;
  NSButton *tooltips;
  NSButton *skinnedCursors;
  NSString *pluginDirectory;

  /* the page of the video */
  NSButton *videoEnabled;
  NSButton *videoAutoOpen;
  NSButton *videoAutoClose;
  NSButton *videoStopClose;
  NSButton *videoUpdateSize;
  NSButton *videoAlbumArt;
  NSButton *videoAutoFullscreen;
  NSButton *videoRemoveFullscreen;
  NSButton *videoFlip;

  /* the page of the playback */
  NSButton *forceMono;

  /* the page of the playback */
  NSButton *replayGain;
  NSPopUpButton *replayGainSource;
  NSButton *replayGainPreferredOnly;
  NSTextField *replayGainNonRg;
  NSTextField *replayGainPreamp;
  NSPopUpButton *threadPriority;

  /* the page of the file types */
  NSButton *enqueueOnDoubleClick;

  /* the page of the titles */
  NSButton *metadataWhenLoaded;
  NSButton *metadataWhenPlayed;
  NSButton *metadataOnlyWhenPlayed;
  NSButton *metadataInBackground;
  NSButton *advancedTitleFormat;
  NSTextField *titleFormat;
  NSButton *convertUnderscores;
  NSButton *convertPercent20;

  std::vector<SkinInfo> skins;
  std::vector<std::string> plugins;
}

- (id)initWithPlayer:(SkinWindow *)thePlayer config:(Config *)theConfig
            delegate:(id<WinampPreferencesDelegate>)theDelegate;

- (void)showPage:(NSString *)page;


/* the values of the options are put into the controls */
- (void)readOptions;

/* the values of the controls are taken out and put into the options */
- (void)writeOptions;

/* the skins of the directory are looked for and put into the list */
- (void)readSkins;

/* the skin that is chosen in the list is taken */
- (void)chooseSkin;

/* the plugins of the player are looked for and put into the lists */
- (void)readPlugins;

/* the plugin that is chosen is written into the options */
- (void)writePlugins;

/* the plugin that is chosen is told to the player */
- (void)pluginChanged:(id)sender;

/* the plugin of the input is told to show its own window */
- (void)configureInputPlugin:(id)sender;

/* the plugin of the output is told to show its own window */
- (void)configureOutputPlugin:(id)sender;

/* the plugin of the sound effects is chosen */
- (void)dspPluginChanged:(id)sender;

/* the plugin of the sound effects is told to show its own window */
- (void)configureDspPlugin:(id)sender;

/* the libraries of the sound effects are read */
- (void)readDspPlugins;

/* the library of the sound effects that is chosen is written */
- (void)writeDspPlugin;

@end

@implementation WinampPreferencesWindow

- (id)initWithPlayer:(SkinWindow *)thePlayer config:(Config *)theConfig
            delegate:(id<WinampPreferencesDelegate>)theDelegate
{
  self = [super initWithContentRect:NSMakeRect(0, 0, kPreferencesWidth, kPreferencesHeight)
                            styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                                       NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable)
                              backing:NSBackingStoreBuffered
                                defer:NO];

  if (!self)
    return nil;

  skinPlayer = thePlayer;
  skinConfig = theConfig;
  preferencesDelegate = theDelegate;

  /* the window is never smaller than the pages need it to be */
  [self setContentMinSize:NSMakeSize(kPreferencesWidth, kPreferencesHeight)];

  [self setTitle:@"Preferences"];
  [self center];

  [self buildPages];
  [self readOptions];
  [self readSkins];
  [self readPlugins];
  [self readDspPlugins];

  return self;
}

/*
  A page of the options is put into the list of the pages on the left.
  The name of it is the one that is shown in the list, and the
  identifier of it is the one that the player asks for.
*/
- (void)addPage:(NSString *)identifier name:(NSString *)name view:(NSView *)view
{
  [pageNames addObject:name];
  [pageIds addObject:identifier];
  [pageViews addObject:view];

  /* the page grows with the window, and stays at the top of it */
  [view setAutoresizingMask:(NSViewWidthSizable | NSViewMinYMargin)];
  [self movePageControlsUp:view];
  [self makePageControlsGrow:view];
}

/*
  The controls of a page were made for a page that was shorter, so they
  are moved up to sit at the top of the page that is made now.
*/
- (void)movePageControlsUp:(NSView *)page
{
  CGFloat up = (CGFloat)(kPreferencesPageHeight - kPreferencesDesignHeight);

  for (NSView *control in page.subviews)
  {
    NSRect frame = control.frame;
    frame.origin.y += up;
    [control setFrame:frame];
  }
}

/*
  The controls of a page grow with the page when the window is made bigger:
  the wide ones get wider, the tall ones get taller, and the ones of the
  right hand column of the page and the ones at the bottom of it stay where
  they are.
*/
- (void)makePageControlsGrow:(NSView *)page
{
  for (NSView *control in page.subviews)
  {
    NSRect frame = control.frame;
    NSUInteger mask = 0;

    /* the controls of the right hand column stay at the right */
    if (NSMinX(frame) >= kPreferencesPageWidth / 2.0)
      mask |= NSViewMinXMargin;
    else if (NSWidth(frame) >= 200)
      mask |= NSViewWidthSizable;

    if (NSMinY(frame) <= 40)
      mask |= NSViewMinYMargin;
    else if (NSHeight(frame) >= 100)
      mask |= NSViewHeightSizable;

    [control setAutoresizingMask:mask];
  }
}

/*
  The pages of the window are made: the options of the player and the skins
  that are installed.  They are chosen in the list of the pages that is on
  the left of the window.
*/
- (void)buildPages
{
  NSView *content = [self contentView];

  pageNames = [[NSMutableArray alloc] init];
  pageIds = [[NSMutableArray alloc] init];
  pageViews = [[NSMutableArray alloc] init];
  shownPageIndex = -1;

  /* the list of the pages on the left */
  NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, kPreferencesSidebarWidth, kPreferencesHeight)];
  [scroll setHasVerticalScroller:YES];
  [scroll setAutoresizingMask:NSViewHeightSizable];
  [scroll setDrawsBackground:NO];
  [content addSubview:scroll];

  pageList = [[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, kPreferencesSidebarWidth, kPreferencesHeight)];
  [pageList setHeaderView:nil];
  [pageList setStyle:NSTableViewStyleSourceList];
  [pageList setRowHeight:24];
  [pageList setDataSource:self];
  [pageList setDelegate:self];

  NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier:@"page"];
  [column setWidth:kPreferencesSidebarWidth - 24];
  [pageList addTableColumn:column];
  [scroll setDocumentView:pageList];

  /* the page that is shown is on the right of the list */
  pageArea = [[NSView alloc] initWithFrame:NSMakeRect(kPreferencesSidebarWidth, 0, kPreferencesPageWidth, kPreferencesPageHeight)];
  [pageArea setAutoresizingMask:(NSViewWidthSizable | NSViewHeightSizable)];
  [content addSubview:pageArea];

  /* the page of the options of the player */
  [self addPage:@"player" name:@"Player" view:[self buildPlayerPage]];

  /* the page of the skins */
  [self addPage:@"skins" name:@"Skins" view:[self buildSkinPage]];

  /* the page of the list of the songs */
  [self addPage:@"playlist" name:@"Playlist" view:[self buildPlaylistPage]];

  /* the page of the network */
  [self addPage:@"network" name:@"Network" view:[self buildNetworkPage]];

  /* the page of the plugins */
  [self addPage:@"plugins" name:@"Plugins" view:[self buildPluginPage]];

  /* the page of the sound effects */
  [self addPage:@"dsp" name:@"DSP/Effects" view:[self buildDspPage]];

  /* the page of the visualiser */
  [self addPage:@"visualisation" name:@"Visualization" view:[self buildVisualisationPage]];

  /* the page of the video */
  [self addPage:@"video" name:@"Video" view:[self buildVideoPage]];

  /* the page of the playback */
  [self addPage:@"playback" name:@"Playback" view:[self buildPlaybackPage]];

  /* the page of the file types */
  [self addPage:@"filetypes" name:@"File Types" view:[self buildFileTypesPage]];

  /* the page of the localization */
  [self addPage:@"localization" name:@"Localization" view:[self buildLocalizationPage]];

  /* the page of the names of the songs */
  [self addPage:@"titles" name:@"Titles" view:[self buildTitlesPage]];

  /* the list of the pages knows them now */
  [pageList reloadData];
}

/*
  The page of the playback.  These are the options that the client of
  windows has for the sound that is played: the priority of the thread
  that plays it and the sound that is put into one channel.
*/
- (NSView *)buildPlaybackPage
{
  NSView *page = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, kPreferencesPageWidth, kPreferencesPageHeight)];

  NSTextField *priorityLabel = [NSTextField labelWithString:@"Playback Thread Priority:"];
  [priorityLabel setFrame:NSMakeRect(20, 300, 240, 18)];
  [priorityLabel setFont:[NSFont boldSystemFontOfSize:11]];
  [page addSubview:priorityLabel];

  threadPriority = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(20, 274, 180, 24)
                                          pullsDown:NO];
  [threadPriority addItemWithTitle:@"Lowest"];
  [threadPriority addItemWithTitle:@"Normal"];
  [threadPriority addItemWithTitle:@"Highest (default)"];
  [threadPriority setTarget:self];
  [threadPriority setAction:@selector(playbackOptionChanged:)];
  [page addSubview:threadPriority];

  NSTextField *audioLabel = [NSTextField labelWithString:@"Audio:"];
  [audioLabel setFrame:NSMakeRect(20, 244, 200, 18)];
  [audioLabel setFont:[NSFont boldSystemFontOfSize:11]];
  [page addSubview:audioLabel];

  forceMono = [self addCheckbox:page
                           text:@"Force mono"
                            at:NSMakePoint(30, 218)];

  /*
    The gain of the song is the one that is written in the tags of the file.
  */
  NSTextField *gainLabel = [NSTextField labelWithString:@"Replay Gain:"];
  [gainLabel setFrame:NSMakeRect(20, 190, 200, 18)];
  [gainLabel setFont:[NSFont boldSystemFontOfSize:11]];
  [page addSubview:gainLabel];

  replayGain = [self addCheckbox:page
                            text:@"Use the gain of the song when it has one"
                             at:NSMakePoint(30, 166)];
  [replayGain setFrame:NSMakeRect(30, 166, 420, 20)];

  NSTextField *sourceLabel = [NSTextField labelWithString:@"The gain of:"];
  [sourceLabel setFrame:NSMakeRect(40, 140, 100, 18)];
  [page addSubview:sourceLabel];

  replayGainSource = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(140, 136, 160, 24)
                                              pullsDown:NO];
  [replayGainSource addItemWithTitle:@"The song"];
  [replayGainSource addItemWithTitle:@"The album of it"];
  [replayGainSource setTarget:self];
  [replayGainSource setAction:@selector(playbackOptionChanged:)];
  [page addSubview:replayGainSource];

  replayGainPreferredOnly = [self addCheckbox:page
                                         text:@"Only when the song has the gain of it"
                                          at:NSMakePoint(40, 108)];
  [replayGainPreferredOnly setFrame:NSMakeRect(40, 108, 420, 20)];

  NSTextField *nonRgLabel = [NSTextField labelWithString:
                              @"The gain of the songs that have none:"];
  [nonRgLabel setFrame:NSMakeRect(40, 82, 260, 18)];
  [page addSubview:nonRgLabel];

  replayGainNonRg = [[NSTextField alloc] initWithFrame:NSMakeRect(310, 78, 70, 22)];
  [replayGainNonRg setTarget:self];
  [replayGainNonRg setAction:@selector(playbackOptionChanged:)];
  [page addSubview:replayGainNonRg];

  NSTextField *preampLabel = [NSTextField labelWithString:@"The gain of them all:"];
  [preampLabel setFrame:NSMakeRect(40, 56, 260, 18)];
  [page addSubview:preampLabel];

  replayGainPreamp = [[NSTextField alloc] initWithFrame:NSMakeRect(310, 52, 70, 22)];
  [replayGainPreamp setTarget:self];
  [replayGainPreamp setAction:@selector(playbackOptionChanged:)];
  [page addSubview:replayGainPreamp];

  NSTextField *note = [NSTextField labelWithString:
                        @"The sound of the song is put into one channel when the switch of it is on.\n"
                        @"The 24 bits of the sound and the sound around are for the client of windows."];
  [note setFrame:NSMakeRect(20, 10, 420, 34)];
  [note setFont:[NSFont systemFontOfSize:11]];
  [note setTextColor:[NSColor grayColor]];
  [note setLineBreakMode:NSLineBreakByWordWrapping];
  [page addSubview:note];

  return page;
}

/*
  The page of the localization.  These are the options that the client of
  windows has for the language of the player: the language packs that are
  installed and the directory of them.
*/
- (NSView *)buildLocalizationPage
{
  NSView *page = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, kPreferencesPageWidth, kPreferencesPageHeight)];

  NSTextField *installedLabel = [NSTextField labelWithString:@"Installed Language Packs"];
  [installedLabel setFrame:NSMakeRect(20, 252, 240, 18)];
  [installedLabel setFont:[NSFont boldSystemFontOfSize:11]];
  [page addSubview:installedLabel];

  NSTextField *english = [NSTextField labelWithString:@"English (the one of the port)"];
  [english setFrame:NSMakeRect(20, 226, 300, 22)];
  [english setFont:[NSFont systemFontOfSize:11]];
  [page addSubview:english];

  NSTextField *note = [NSTextField labelWithString:
    @"The port is written in English, so there are no language packs to install.  The\n"
    @"client of windows has a directory of the language packs and a way of switching\n"
    @"between them, which needs a translation of the words of the player."];
  [note setFrame:NSMakeRect(20, 150, 420, 70)];
  [note setFont:[NSFont systemFontOfSize:11]];
  [note setTextColor:[NSColor grayColor]];
  [note setLineBreakMode:NSLineBreakByWordWrapping];
  [page addSubview:note];

  NSButton *findButton = [[NSButton alloc] initWithFrame:NSMakeRect(20, 100, 170, 24)];
  [findButton setBezelStyle:NSBezelStyleRounded];
  [findButton setTitle:@"Find more languages"];
  [findButton setTarget:self];
  [findButton setAction:@selector(findLanguages:)];
  [page addSubview:findButton];

  return page;
}

/*
  The website of the player is opened, so that the language packs of the
  client of windows can be looked at.
*/
- (void)findLanguages:(id)sender
{
  NSURL *url = [NSURL URLWithString:@"https://winamp.com/"];
  if (url)
    [[NSWorkspace sharedWorkspace] openURL:url];
}

/*
  The page of the file types.  These are the options that the client of
  windows has for the kinds of the files that the player reads: the
  associations of the system and the way the files that are opened with
  a double click are put in the list of the songs.
*/
- (NSView *)buildFileTypesPage
{
  NSView *page = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, kPreferencesPageWidth, kPreferencesPageHeight)];

  NSTextField *typesLabel = [NSTextField labelWithString:@"Recognized File Types:"];
  [typesLabel setFrame:NSMakeRect(20, 252, 240, 18)];
  [typesLabel setFont:[NSFont boldSystemFontOfSize:11]];
  [page addSubview:typesLabel];

  NSTextField *types = [NSTextField labelWithString:
    @"mp3   m4a   aac   wav   aiff   alac   caf   flac   ogg"];
  [types setFrame:NSMakeRect(20, 226, 420, 22)];
  [types setFont:[NSFont monospacedSystemFontOfSize:11 weight:NSFontWeightRegular]];
  [page addSubview:types];

  NSButton *defaultButton = [[NSButton alloc] initWithFrame:NSMakeRect(20, 190, 170, 24)];
  [defaultButton setBezelStyle:NSBezelStyleRounded];
  [defaultButton setTitle:@"Set Default Programs..."];
  [defaultButton setTarget:self];
  [defaultButton setAction:@selector(setDefaultPrograms:)];
  [page addSubview:defaultButton];

  NSTextField *enqueueLabel = [NSTextField labelWithString:@"Double Click:"];
  [enqueueLabel setFrame:NSMakeRect(20, 160, 200, 18)];
  [enqueueLabel setFont:[NSFont boldSystemFontOfSize:11]];
  [page addSubview:enqueueLabel];

  enqueueOnDoubleClick = [self addCheckbox:page
                                     text:@"Enqueue files on double click"
                                      at:NSMakePoint(30, 134)];
  [enqueueOnDoubleClick setAction:@selector(fileTypesOptionChanged:)];

  NSTextField *note = [NSTextField labelWithString:
    @"The kinds of the files that the player reads are declared in the bundle of it.  The files that are\n"
    @"opened with a double click are put in the list of the songs, or they replace it."];
  [note setFrame:NSMakeRect(20, 60, 420, 60)];
  [note setFont:[NSFont systemFontOfSize:11]];
  [note setTextColor:[NSColor grayColor]];
  [note setLineBreakMode:NSLineBreakByWordWrapping];
  [page addSubview:note];

  return page;
}

/*
  The window of the system is opened, so that the player can be chosen as
  the one that opens the files of the kinds that it reads.
*/
- (void)setDefaultPrograms:(id)sender
{
  NSURL *url = [NSURL URLWithString:@"x-apple.systempreferences:com.apple.LaunchServices-Settings.extension"];
  if (url)
    [[NSWorkspace sharedWorkspace] openURL:url];
}

/*
  The page of the names of the songs.  These are the options that the client
  of windows has for the names: when the names of the tags of the files are
  read, the way the name of a song is written out of them and the way the
  names of the files are written.
*/
- (NSView *)buildTitlesPage
{
  NSView *page = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, kPreferencesPageWidth, kPreferencesPageHeight)];

  NSTextField *readingLabel = [NSTextField labelWithString:@"Metadata Reading:"];
  [readingLabel setFrame:NSMakeRect(20, 252, 200, 18)];
  [readingLabel setFont:[NSFont boldSystemFontOfSize:11]];
  [page addSubview:readingLabel];

  metadataWhenLoaded = [self addRadio:page
                                 text:@"Read metadata when the files are loaded into the player"
                                  at:NSMakePoint(30, 230)];
  metadataWhenPlayed = [self addRadio:page
                                 text:@"Read metadata when the songs are played or looked at"
                                  at:NSMakePoint(30, 210)];
  metadataOnlyWhenPlayed = [self addRadio:page
                                     text:@"Read metadata only when the songs are played"
                                      at:NSMakePoint(30, 190)];
  metadataInBackground = [self addRadio:page
                                   text:@"Read metadata in the background (default)"
                                    at:NSMakePoint(30, 170)];

  NSTextField *formatLabel = [NSTextField labelWithString:@"Advanced Title Formatting:"];
  [formatLabel setFrame:NSMakeRect(20, 140, 240, 18)];
  [formatLabel setFont:[NSFont boldSystemFontOfSize:11]];
  [page addSubview:formatLabel];

  advancedTitleFormat = [self addCheckbox:page
                                     text:@"Use advanced title formatting when possible"
                                      at:NSMakePoint(30, 118)];

  NSTextField *example = [NSTextField labelWithString:@"Example: %artist% - %title%"];
  [example setFrame:NSMakeRect(20, 96, 240, 18)];
  [example setFont:[NSFont systemFontOfSize:11]];
  [example setTextColor:[NSColor grayColor]];
  [page addSubview:example];

  titleFormat = [[NSTextField alloc] initWithFrame:NSMakeRect(20, 70, 300, 22)];
  [titleFormat setTarget:self];
  [titleFormat setAction:@selector(titleOptionChanged:)];
  [page addSubview:titleFormat];

  NSButton *defaultButton = [[NSButton alloc] initWithFrame:NSMakeRect(330, 70, 80, 22)];
  [defaultButton setBezelStyle:NSBezelStyleRounded];
  [defaultButton setTitle:@"Default"];
  [defaultButton setTarget:self];
  [defaultButton setAction:@selector(defaultTitleFormat:)];
  [page addSubview:defaultButton];

  NSButton *helpButton = [[NSButton alloc] initWithFrame:NSMakeRect(416, 70, 40, 22)];
  [helpButton setBezelStyle:NSBezelStyleRounded];
  [helpButton setTitle:@"Help"];
  [helpButton setTarget:self];
  [helpButton setAction:@selector(helpTitleFormat:)];
  [page addSubview:helpButton];

  convertUnderscores = [self addCheckbox:page
                                     text:@"Show underscores in titles as spaces"
                                      at:NSMakePoint(20, 40)];
  convertPercent20 = [self addCheckbox:page
                                   text:@"Show '%20's in titles as spaces"
                                    at:NSMakePoint(20, 18)];

  return page;
}

/*
  A button of a choice of the ones that are wanted is put in the page.
*/
- (NSButton *)addRadio:(NSView *)page text:(NSString *)text at:(NSPoint)where
{
  NSButton *box = [[NSButton alloc] initWithFrame:NSMakeRect(where.x, where.y, 400, 20)];
  [box setButtonType:NSButtonTypeRadio];
  [box setTitle:text];
  [box setTarget:self];
  [box setAction:@selector(titleOptionChanged:)];
  [page addSubview:box];

  return box;
}

/*
  A group of the buttons of a choice of the ones that are wanted is put in
  the page.  The buttons of a group are the ones of a choice between each
  other.
*/
- (NSView *)addRadioGroup:(NSView *)page at:(NSPoint)where size:(NSSize)size
{
  NSView *group = [[NSView alloc] initWithFrame:NSMakeRect(where.x, where.y, size.width, size.height)];
  [page addSubview:group];

  return group;
}

/*
  The page of the visualiser.  These are the options that the client of
  windows has for the bands of the spectrum and for the shape of the sound.
*/
- (NSView *)buildVisualisationPage
{
  NSView *page = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, kPreferencesPageWidth, kPreferencesPageHeight)];

  /*
    The plugin of the visualiser that draws the sound of the song in a
    window of its own.
  */
  visPluginNames = [[NSMutableArray alloc] init];
  [visPluginNames addObject:@"No plugin"];

  {
    std::vector<std::wstring> visPlugins;

    if (skinPlayer && skinPlayer->getPlayback())
      visPlugins = skinPlayer->getPlayback()->listVisPlugins();

    for (size_t i = 0; i < visPlugins.size(); i++)
    {
      std::string narrow;
      for (size_t at = 0; visPlugins[i][at]; at++)
        narrow += (char)(visPlugins[i][at] & 0xFF);

      [visPluginNames addObject:NSStringFromUtf8(narrow)];
    }
  }

  NSTextField *pluginLabel = [NSTextField labelWithString:@"The plugin of the visualiser:"];
  [pluginLabel setFrame:NSMakeRect(20, 352, 240, 18)];
  [pluginLabel setFont:[NSFont boldSystemFontOfSize:11]];
  [page addSubview:pluginLabel];

  visPluginButton = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(20, 326, 230, 24)
                                             pullsDown:NO];
  for (size_t i = 0; i < [visPluginNames count]; i++)
    [visPluginButton addItemWithTitle:[visPluginNames objectAtIndex:i]];
  [visPluginButton setTarget:self];
  [visPluginButton setAction:@selector(visPluginChanged:)];
  [page addSubview:visPluginButton];

  NSTextField *modeLabel = [NSTextField labelWithString:@"The visualiser:"];
  [modeLabel setFrame:NSMakeRect(20, 300, 200, 18)];
  [modeLabel setFont:[NSFont boldSystemFontOfSize:11]];
  [page addSubview:modeLabel];

  NSView *modeGroup = [self addRadioGroup:page at:NSMakePoint(20, 240) size:NSMakeSize(230, 60)];

  analyserModeButtons[0] = [self addRadio:modeGroup
                                   text:@"The bands of the spectrum"
                                    at:NSMakePoint(10, 40)];
  analyserModeButtons[1] = [self addRadio:modeGroup
                                   text:@"The shape of the sound"
                                    at:NSMakePoint(10, 20)];
  analyserModeButtons[2] = [self addRadio:modeGroup
                                   text:@"No visualiser"
                                    at:NSMakePoint(10, 0)];

  NSTextField *styleLabel = [NSTextField labelWithString:@"The colour of the bands:"];
  [styleLabel setFrame:NSMakeRect(20, 212, 220, 18)];
  [styleLabel setFont:[NSFont boldSystemFontOfSize:11]];
  [page addSubview:styleLabel];

  NSView *styleGroup = [self addRadioGroup:page at:NSMakePoint(20, 152) size:NSMakeSize(230, 60)];

  analyserStyleButtons[0] = [self addRadio:styleGroup
                                    text:@"The normal colour"
                                     at:NSMakePoint(10, 40)];
  analyserStyleButtons[1] = [self addRadio:styleGroup
                                    text:@"The fire"
                                     at:NSMakePoint(10, 20)];
  analyserStyleButtons[2] = [self addRadio:styleGroup
                                    text:@"The line"
                                     at:NSMakePoint(10, 0)];

  NSTextField *falloffLabel = [NSTextField labelWithString:
                                @"The speed of the fall of the bands:"];
  [falloffLabel setFrame:NSMakeRect(20, 124, 230, 18)];
  [falloffLabel setFont:[NSFont boldSystemFontOfSize:11]];
  [page addSubview:falloffLabel];

  analyserFalloffSlider = [[NSSlider alloc] initWithFrame:NSMakeRect(30, 104, 190, 20)];
  [analyserFalloffSlider setMinValue:0];
  [analyserFalloffSlider setMaxValue:4];
  [analyserFalloffSlider setTarget:self];
  [analyserFalloffSlider setAction:@selector(visualisationOptionChanged:)];
  [page addSubview:analyserFalloffSlider];

  NSTextField *slow = [NSTextField labelWithString:@"Slow"];
  [slow setFrame:NSMakeRect(30, 86, 60, 18)];
  [slow setFont:[NSFont systemFontOfSize:11]];
  [slow setTextColor:[NSColor grayColor]];
  [page addSubview:slow];

  NSTextField *fast = [NSTextField labelWithString:@"Fast"];
  [fast setFrame:NSMakeRect(170, 86, 60, 18)];
  [fast setFont:[NSFont systemFontOfSize:11]];
  [fast setTextColor:[NSColor grayColor]];
  [page addSubview:fast];

  NSTextField *widthLabel = [NSTextField labelWithString:@"The width of the bands:"];
  [widthLabel setFrame:NSMakeRect(270, 300, 200, 18)];
  [widthLabel setFont:[NSFont boldSystemFontOfSize:11]];
  [page addSubview:widthLabel];

  NSView *widthGroup = [self addRadioGroup:page at:NSMakePoint(270, 260) size:NSMakeSize(190, 40)];

  analyserWidthButtons[0] = [self addRadio:widthGroup
                                   text:@"Thin"
                                    at:NSMakePoint(10, 20)];
  analyserWidthButtons[1] = [self addRadio:widthGroup
                                   text:@"Thick"
                                    at:NSMakePoint(110, 20)];

  analyserPeaksButton = [self addCheckbox:page
                                    text:@"Show the mark of the top"
                                     at:NSMakePoint(280, 232)];
  [analyserPeaksButton setFrame:NSMakeRect(280, 232, 200, 20)];

  NSTextField *peakLabel = [NSTextField labelWithString:
                             @"The speed of the fall of the mark:"];
  [peakLabel setFrame:NSMakeRect(270, 204, 220, 18)];
  [peakLabel setFont:[NSFont boldSystemFontOfSize:11]];
  [page addSubview:peakLabel];

  analyserPeakFalloffSlider = [[NSSlider alloc] initWithFrame:NSMakeRect(280, 184, 190, 20)];
  [analyserPeakFalloffSlider setMinValue:0];
  [analyserPeakFalloffSlider setMaxValue:4];
  [analyserPeakFalloffSlider setTarget:self];
  [analyserPeakFalloffSlider setAction:@selector(visualisationOptionChanged:)];
  [page addSubview:analyserPeakFalloffSlider];

  NSTextField *slowPeak = [NSTextField labelWithString:@"Slow"];
  [slowPeak setFrame:NSMakeRect(280, 166, 60, 18)];
  [slowPeak setFont:[NSFont systemFontOfSize:11]];
  [slowPeak setTextColor:[NSColor grayColor]];
  [page addSubview:slowPeak];

  NSTextField *fastPeak = [NSTextField labelWithString:@"Fast"];
  [fastPeak setFrame:NSMakeRect(420, 166, 60, 18)];
  [fastPeak setFont:[NSFont systemFontOfSize:11]];
  [fastPeak setTextColor:[NSColor grayColor]];
  [page addSubview:fastPeak];

  NSTextField *scopeLabel = [NSTextField labelWithString:
                              @"The shape of the sound:"];
  [scopeLabel setFrame:NSMakeRect(270, 138, 220, 18)];
  [scopeLabel setFont:[NSFont boldSystemFontOfSize:11]];
  [page addSubview:scopeLabel];

  NSView *scopeGroup = [self addRadioGroup:page at:NSMakePoint(270, 78) size:NSMakeSize(230, 60)];

  oscilloscopeStyleButtons[0] = [self addRadio:scopeGroup
                                      text:@"The points"
                                       at:NSMakePoint(10, 40)];
  oscilloscopeStyleButtons[1] = [self addRadio:scopeGroup
                                      text:@"The lines"
                                       at:NSMakePoint(10, 20)];
  oscilloscopeStyleButtons[2] = [self addRadio:scopeGroup
                                      text:@"The whole of it"
                                       at:NSMakePoint(10, 0)];

  /*
    The things of the analyser tell the player about the change, the
    same way the other things of the page do it.
  */
  for (int i = 0; i < 3; i++)
  {
    [analyserModeButtons[i] setAction:@selector(visualisationOptionChanged:)];
    [analyserStyleButtons[i] setAction:@selector(visualisationOptionChanged:)];
    [oscilloscopeStyleButtons[i] setAction:@selector(visualisationOptionChanged:)];
  }

  [analyserWidthButtons[0] setAction:@selector(visualisationOptionChanged:)];
  [analyserWidthButtons[1] setAction:@selector(visualisationOptionChanged:)];
  [analyserPeaksButton setAction:@selector(visualisationOptionChanged:)];

  return page;
}

/*
  The page of the video.  These are the options that the client of
  windows has for the window of the video.
*/
- (NSView *)buildVideoPage
{
  NSView *page = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, kPreferencesPageWidth, kPreferencesPageHeight)];

  videoEnabled = [self addCheckbox:page
                              text:@"Enable video support"
                              at:NSMakePoint(20, 276)];

  videoAlbumArt = [self addCheckbox:page
                               text:@"Show the album art of the song in the video window"
                               at:NSMakePoint(40, 252)];
  [videoAlbumArt setFrame:NSMakeRect(40, 252, 410, 20)];

  NSTextField *playbackLabel = [NSTextField labelWithString:@"Video playback:"];
  [playbackLabel setFrame:NSMakeRect(20, 224, 200, 18)];
  [playbackLabel setFont:[NSFont boldSystemFontOfSize:11]];
  [page addSubview:playbackLabel];

  videoAutoOpen = [self addCheckbox:page
                               text:@"Display the video window when video playback begins"
                               at:NSMakePoint(40, 196)];
  [videoAutoOpen setFrame:NSMakeRect(40, 196, 410, 20)];

  videoAutoClose = [self addCheckbox:page
                                text:@"Close the video window after video playback ends"
                                at:NSMakePoint(40, 172)];
  [videoAutoClose setFrame:NSMakeRect(40, 172, 410, 20)];

  videoStopClose = [self addCheckbox:page
                                text:@"Stop playback when video window is closed"
                                at:NSMakePoint(40, 148)];
  [videoStopClose setFrame:NSMakeRect(40, 148, 410, 20)];

  videoUpdateSize = [self addCheckbox:page
                                 text:@"Resize video window to fit video"
                                 at:NSMakePoint(40, 124)];
  [videoUpdateSize setFrame:NSMakeRect(40, 124, 410, 20)];

  videoAutoFullscreen = [self addCheckbox:page
                                    text:@"Enable fullscreen on start"
                                    at:NSMakePoint(40, 100)];
  [videoAutoFullscreen setFrame:NSMakeRect(40, 100, 410, 20)];

  videoRemoveFullscreen = [self addCheckbox:page
                                     text:@"Remove fullscreen on stop"
                                     at:NSMakePoint(40, 76)];
  [videoRemoveFullscreen setFrame:NSMakeRect(40, 76, 410, 20)];

  videoFlip = [self addCheckbox:page
                          text:@"Vertically flip the videos"
                           at:NSMakePoint(40, 52)];
  [videoFlip setFrame:NSMakeRect(40, 52, 410, 20)];

  NSTextField *note = [NSTextField labelWithString:
                        @"The video of a song is shown in a window of its own.\n"
                        @"The sound of the song comes out of the player."];
  [note setFrame:NSMakeRect(20, 14, 410, 40)];
  [note setFont:[NSFont systemFontOfSize:11]];
  [note setTextColor:[NSColor grayColor]];
  [note setLineBreakMode:NSLineBreakByWordWrapping];
  [page addSubview:note];

  return page;
}

/*
  The page of the list of the songs.  These are the options that the
  client of windows has for the list: the font of the names of the
  songs, the way they are written and the way the list is scrolled.
*/
- (NSView *)buildPlaylistPage
{
  NSView *page = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, kPreferencesPageWidth, kPreferencesPageHeight)];

  NSTextField *sizeLabel = [NSTextField labelWithString:@"Font size of the list:"];
  [sizeLabel setFrame:NSMakeRect(20, 288, 200, 18)];
  [page addSubview:sizeLabel];

  playlistFontSize = [[NSTextField alloc] initWithFrame:NSMakeRect(230, 284, 60, 22)];
  [playlistFontSize setTarget:self];
  [playlistFontSize setAction:@selector(optionChanged:)];
  [page addSubview:playlistFontSize];

  playlistCustomFont = [self addCheckbox:page
                                     text:@"Use a font that is chosen for the list"
                                       at:NSMakePoint(20, 258)];

  NSTextField *nameLabel = [NSTextField labelWithString:@"The font of the list:"];
  [nameLabel setFrame:NSMakeRect(40, 228, 180, 18)];
  [page addSubview:nameLabel];

  playlistFontName = [[NSTextField alloc] initWithFrame:NSMakeRect(230, 224, 220, 22)];
  [playlistFontName setTarget:self];
  [playlistFontName setAction:@selector(optionChanged:)];
  [page addSubview:playlistFontName];

  NSTextField *directionLabel = [NSTextField labelWithString:@"The way the names are written:"];
  [directionLabel setFrame:NSMakeRect(20, 196, 210, 18)];
  [page addSubview:directionLabel];

  playlistDirection = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(240, 192, 200, 24)];
  [playlistDirection addItemWithTitle:@"Automatic"];
  [playlistDirection addItemWithTitle:@"From the left to the right"];
  [playlistDirection addItemWithTitle:@"From the right to the left"];
  [playlistDirection setTarget:self];
  [playlistDirection setAction:@selector(optionChanged:)];
  [page addSubview:playlistDirection];

  NSTextField *scrollLabel = [NSTextField labelWithString:@"The songs the wheel of the mouse scrolls:"];
  [scrollLabel setFrame:NSMakeRect(20, 164, 260, 18)];
  [page addSubview:scrollLabel];

  playlistScrollSize = [[NSTextField alloc] initWithFrame:NSMakeRect(280, 160, 60, 22)];
  [playlistScrollSize setTarget:self];
  [playlistScrollSize setAction:@selector(optionChanged:)];
  [page addSubview:playlistScrollSize];

  playlistWheelDouble = [self addCheckbox:page
                                      text:@"The wheel of the mouse scrolls two songs at a time"
                                        at:NSMakePoint(20, 132)];

  /*
    The songs of the list do not go on by themselves when the song that
    plays is over, when the switch of it is on.
  */
  manualAdvance = [self addCheckbox:page
                                text:@"Manual playlist advance"
                                  at:NSMakePoint(20, 110)];

  sortFilesByName = [self addCheckbox:page
                                 text:@"When loading multiple files, sort files by name"
                                   at:NSMakePoint(20, 88)];

  /*
    The window of the list of the songs is made another size freely, and
    not in the steps of the pieces of the skin, when the option of it is on.
  */
  playlistFreeSize = [self addCheckbox:page
                                   text:@"Make the window of the list any size"
                                     at:NSMakePoint(20, 66)];

  /*
    The rate of the shuffle: the order of the songs changes a little when it
    is slow and a lot when it is fast.
  */
  NSTextField *morphLabel = [NSTextField labelWithString:@"Shuffle Morph Rate:"];
  [morphLabel setFrame:NSMakeRect(20, 44, 200, 18)];
  [morphLabel setFont:[NSFont boldSystemFontOfSize:11]];
  [page addSubview:morphLabel];

  shuffleMorphRate = [[NSSlider alloc] initWithFrame:NSMakeRect(20, 22, 300, 20)];
  [shuffleMorphRate setMinValue:0];
  [shuffleMorphRate setMaxValue:50];
  [shuffleMorphRate setTarget:self];
  [shuffleMorphRate setAction:@selector(optionChanged:)];
  [page addSubview:shuffleMorphRate];

  NSTextField *slow = [NSTextField labelWithString:@"Slow"];
  [slow setFrame:NSMakeRect(20, 26, 60, 18)];
  [slow setFont:[NSFont systemFontOfSize:11]];
  [slow setTextColor:[NSColor grayColor]];
  [page addSubview:slow];

  NSTextField *fast = [NSTextField labelWithString:@"Fast"];
  [fast setFrame:NSMakeRect(280, 26, 60, 18)];
  [fast setFont:[NSFont systemFontOfSize:11]];
  [fast setTextColor:[NSColor grayColor]];
  [page addSubview:fast];

  return page;
}

/*
  The page of the plugins of the player.  The plugin that reads the songs
  and the plugin that writes the sound are chosen in it.
*/
- (NSView *)buildPluginPage
{
  NSView *page = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, kPreferencesPageWidth, kPreferencesPageHeight)];

  NSTextField *inputLabel = [NSTextField labelWithString:@"Input plugins:"];
  [inputLabel setFrame:NSMakeRect(20, 290, 200, 18)];
  [page addSubview:inputLabel];

  inputPlugin = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(20, 262, 280, 24)];
  [inputPlugin setTarget:self];
  [inputPlugin setAction:@selector(pluginChanged:)];
  [page addSubview:inputPlugin];

  NSButton *configureInput = [[NSButton alloc] initWithFrame:NSMakeRect(310, 262, 150, 24)];
  [configureInput setTitle:@"Configure..."];
  [configureInput setBezelStyle:NSBezelStyleRounded];
  [configureInput setTarget:self];
  [configureInput setAction:@selector(configureInputPlugin:)];
  [page addSubview:configureInput];

  NSTextField *outputLabel = [NSTextField labelWithString:@"Output plugins:"];
  [outputLabel setFrame:NSMakeRect(20, 220, 200, 18)];
  [page addSubview:outputLabel];

  outputPlugin = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(20, 192, 280, 24)];
  [outputPlugin setTarget:self];
  [outputPlugin setAction:@selector(pluginChanged:)];
  [page addSubview:outputPlugin];

  NSButton *configureOutput = [[NSButton alloc] initWithFrame:NSMakeRect(310, 192, 150, 24)];
  [configureOutput setTitle:@"Configure..."];
  [configureOutput setBezelStyle:NSBezelStyleRounded];
  [configureOutput setTarget:self];
  [configureOutput setAction:@selector(configureOutputPlugin:)];
  [page addSubview:configureOutput];

  NSTextField *note = [NSTextField labelWithString:
    @"The plugins of the player are in the folder of the plugins.  The new plugin is used the next time the player is opened."];
  [note setFrame:NSMakeRect(20, 140, 440, 34)];
  [note setEditable:NO];
  [page addSubview:note];

  return page;
}

/*
  The page of the sound effects.  The plugins of them are in the folder of
  the plugins, and the one that is chosen changes the sound of the song.
*/
- (NSView *)buildDspPage
{
  NSView *page = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, kPreferencesPageWidth, kPreferencesPageHeight)];

  NSTextField *label = [NSTextField labelWithString:@"Sound effects:"];
  [label setFrame:NSMakeRect(20, 290, 200, 18)];
  [page addSubview:label];

  dspPlugin = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(20, 262, 280, 24)];
  [dspPlugin setTarget:self];
  [dspPlugin setAction:@selector(dspPluginChanged:)];
  [page addSubview:dspPlugin];

  NSButton *configure = [[NSButton alloc] initWithFrame:NSMakeRect(310, 262, 150, 24)];
  [configure setTitle:@"Configure..."];
  [configure setBezelStyle:NSBezelStyleRounded];
  [configure setTarget:self];
  [configure setAction:@selector(configureDspPlugin:)];
  [page addSubview:configure];

  NSTextField *note = [NSTextField labelWithString:
    @"The plugins of the sound effects are in the folder of the plugins.\n"
    @"The one that is chosen changes the sound of the song."];
  [note setFrame:NSMakeRect(20, 210, 440, 34)];
  [note setFont:[NSFont systemFontOfSize:11]];
  [note setEditable:NO];
  [page addSubview:note];

  return page;
}

/*
  The page of the options of the player.  They are the options that the
  client of windows has: the window that is in front of the other windows,
  the window that is twice the size, the time that is left instead of the
  time that is gone and the two switches of the list of the songs.
*/
- (NSView *)buildPlayerPage
{
  NSView *page = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, kPreferencesPageWidth, kPreferencesPageHeight)];

  int y = 292;

  alwaysOnTop = [self addCheckbox:page
                              text:@"Always On Top"
                                at:NSMakePoint(20, y)];
  y -= 20;

  doubleSize = [self addCheckbox:page
                             text:@"Double Size"
                               at:NSMakePoint(20, y)];
  y -= 20;

  equalizerDoubleSize = [self addCheckbox:page
                                     text:@"Use the double size setting on the equalizer as well as the main window"
                                       at:NSMakePoint(20, y)];
  /* the text of this one is longer than the one of the other options */
  [equalizerDoubleSize setFrame:NSMakeRect(20, y, 460, 20)];
  y -= 20;

  timeLeft = [self addCheckbox:page
                            text:@"Time Remaining"
                              at:NSMakePoint(20, y)];
  y -= 20;

  shuffle = [self addCheckbox:page
                           text:@"Shuffle"
                             at:NSMakePoint(20, y)];
  y -= 20;

  repeat = [self addCheckbox:page
                          text:@"Repeat"
                            at:NSMakePoint(20, y)];
  y -= 20;

  oldSchoolButtons = [self addCheckbox:page
                                text:@"Oldschool playlist buttons"
                                  at:NSMakePoint(20, y)];
  y -= 20;

  songNumber = [self addCheckbox:page
                             text:@"Show playlist position"
                               at:NSMakePoint(20, y)];
  y -= 20;

  skinFont = [self addCheckbox:page
                          text:@"Use the font of the skin for the title"
                            at:NSMakePoint(20, y)];
  y -= 20;

  noMouseWheel = [self addCheckbox:page
                               text:@"Prevent the mouse wheel from altering the volume"
                                 at:NSMakePoint(20, y)];
  y -= 20;

  recycleBin = [self addCheckbox:page
                             text:@"Recycle permanently deleted files"
                               at:NSMakePoint(20, y)];
  y -= 20;

  numbersInPlaylist = [self addCheckbox:page
                                    text:@"Show the numbers of the songs in the playlist"
                                      at:NSMakePoint(20, y)];
  y -= 20;

  zeroPadNumbers = [self addCheckbox:page
                                text:@"Fill the numbers of the songs with zeros"
                                  at:NSMakePoint(20, y)];
  y -= 20;

  splashScreen = [self addCheckbox:page
                               text:@"Show the picture of the player when it starts"
                                 at:NSMakePoint(20, y)];
  y -= 20;

  /*
    The windows of the player are put against each other when they are
    moved.  The distance of the putting together is given in pixels.
  */
  snapWindows = [self addCheckbox:page
                              text:@"Dock skinned windows at"
                                at:NSMakePoint(20, y)];

  snapLength = [[NSTextField alloc] initWithFrame:NSMakeRect(180, y, 50, 20)];
  [snapLength setTarget:self];
  [snapLength setAction:@selector(optionChanged:)];
  [page addSubview:snapLength];

  NSTextField *pixels = [NSTextField labelWithString:@"pixels"];
  [pixels setFrame:NSMakeRect(236, y, 60, 20)];
  [page addSubview:pixels];
  y -= 20;

  /* the tips of the windows of the player are shown */
  tooltips = [self addCheckbox:page
                          text:@"Display tooltips in Winamp's windows"
                            at:NSMakePoint(20, y)];
  y -= 20;

  /* the pointers of the mouse are the ones of the skin */
  skinnedCursors = [self addCheckbox:page
                               text:@"Use skinned mouse cursors"
                                 at:NSMakePoint(20, y)];
  y -= 20;

  /* the bar of the title of the windows is dimmed when they are not in
     front */
  dimTitleBar = [self addCheckbox:page
                             text:@"Dim the title bar when the window is not in front"
                               at:NSMakePoint(20, y)];
  y -= 20;

  /* the bar of the buttons at the left of the window of the player */
  showClutterBar = [self addCheckbox:page
                                text:@"Show the buttons at the left of the window"
                                  at:NSMakePoint(20, y)];
  y -= 20;

  /* the player comes to the front when files are dropped on it */
  dropAlwaysOnTop = [self addCheckbox:page
                                  text:@"Bring the player to the front when files are dropped on it"
                                    at:NSMakePoint(20, y)];

  return page;
}

/*
  The page of the network.  The player takes the songs of the network
  down into a file of the system, and the options of it are here.
*/
- (NSView *)buildNetworkPage
{
  NSView *page = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, kPreferencesPageWidth, kPreferencesPageHeight)];

  int y = 292;

  /*
    The player is in the network or it is not.
  */
  NSTextField *mode = [NSTextField labelWithString:@"The player is in the network:"];
  [mode setFrame:NSMakeRect(20, y + 3, 200, 20)];
  [page addSubview:mode];

  internetMode = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(230, y, 250, 25)];
  [internetMode addItemWithTitle:@"Always"];
  [internetMode addItemWithTitle:@"Only when the mac is in a network"];
  [internetMode addItemWithTitle:@"Never"];
  [internetMode setTarget:self];
  [internetMode setAction:@selector(optionChanged:)];
  [page addSubview:internetMode];
  y -= 30;

  /* the place of the network that the songs come through */
  NSTextField *proxy = [NSTextField labelWithString:@"The proxy of the network:"];
  [proxy setFrame:NSMakeRect(20, y + 3, 200, 20)];
  [page addSubview:proxy];

  proxyField = [[NSTextField alloc] initWithFrame:NSMakeRect(230, y, 250, 22)];
  [proxyField setTarget:self];
  [proxyField setAction:@selector(optionChanged:)];
  [page addSubview:proxyField];
  y -= 30;

  /* the player looks for a version of itself that is newer */
  checkForUpdates = [self addCheckbox:page
                                 text:@"Check for a new version of the player"
                                   at:NSMakePoint(20, y)];

  return page;
}

/*
  The page of the skins.  It is the browser of the skins: the list of the
  skins that are installed, the directory they are in and what is written
  about the skin that is in use.
*/
- (NSView *)buildSkinPage
{
  NSView *page = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, kPreferencesPageWidth, kPreferencesPageHeight)];

  NSTextField *installed = [NSTextField labelWithString:@"Installed skins:"];
  [installed setFrame:NSMakeRect(20, 300, 200, 18)];
  [page addSubview:installed];

  /* the place the skins are looked for in */
  NSTextField *place = [NSTextField labelWithString:@"Skins directory:"];
  [place setFrame:NSMakeRect(300, 300, 120, 18)];
  [page addSubview:place];

  skinsDirectoryField = [[NSTextField alloc] initWithFrame:NSMakeRect(300, 282, 160, 18)];
  [skinsDirectoryField setEditable:NO];
  [skinsDirectoryField setBezeled:NO];
  [skinsDirectoryField setDrawsBackground:NO];
  [skinsDirectoryField setSelectable:YES];
  [skinsDirectoryField setFont:[NSFont systemFontOfSize:10]];
  [page addSubview:skinsDirectoryField];

  /* the list of the skins */
  NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(20, 110, 260, 180)];
  [scroll setHasVerticalScroller:YES];
  [scroll setBorderType:NSBezelBorder];
  [scroll setAutoresizingMask:(NSViewWidthSizable | NSViewMinYMargin)];

  skinList = [[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, 260, 180)];
  [skinList setHeaderView:nil];
  [skinList addTableColumn:[[NSTableColumn alloc] initWithIdentifier:@"name"]];
  [skinList setDataSource:self];
  [skinList setDelegate:self];
  [skinList setTarget:self];
  [skinList setDoubleAction:@selector(chooseSkin)];
  [[[skinList tableColumns] objectAtIndex:0] setWidth:250];
  [scroll setDocumentView:skinList];
  [page addSubview:scroll];

  /* the directory of the skins */
  NSButton *choose = [[NSButton alloc] initWithFrame:NSMakeRect(300, 250, 160, 28)];
  [choose setTitle:@"Set skins directory..."];
  [choose setBezelStyle:NSBezelStyleRounded];
  [choose setTarget:self];
  [choose setAction:@selector(chooseSkinsDirectory)];
  [page addSubview:choose];

  randomSkin = [self addCheckbox:page
                             text:@"Random skin on play"
                               at:NSMakePoint(300, 210)];

  /* the information of the skin that is in use */
  NSTextField *information = [NSTextField labelWithString:@"Current skin information:"];
  [information setFrame:NSMakeRect(20, 90, 200, 18)];
  [page addSubview:information];

  NSScrollView *textScroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(20, 20, 440, 62)];
  [textScroll setHasVerticalScroller:YES];
  [textScroll setBorderType:NSBezelBorder];
  [textScroll setAutoresizingMask:(NSViewWidthSizable | NSViewHeightSizable)];

  skinInformation = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 440, 62)];
  [skinInformation setEditable:NO];
  [textScroll setDocumentView:skinInformation];
  [page addSubview:textScroll];

  return page;
}

/*
  A box that is checked is put into a page of the window.
*/
- (NSButton *)addCheckbox:(NSView *)page text:(NSString *)text at:(NSPoint)where
{
  NSButton *box = [[NSButton alloc] initWithFrame:NSMakeRect(where.x, where.y, 340, 20)];
  [box setButtonType:NSButtonTypeSwitch];
  [box setTitle:text];
  [box setTarget:self];
  [box setAction:@selector(optionChanged:)];
  [page addSubview:box];

  return box;
}

/*
  The page that is chosen is put into the area of the pages.
*/
- (void)showPageAtIndex:(NSInteger)index
{
  if (index < 0 || index >= (NSInteger)pageViews.count)
    return;

  NSView *page = (NSView *)[pageViews objectAtIndex:(NSUInteger)index];
  if (page.superview != pageArea)
  {
    for (NSView *view in pageArea.subviews)
      [view removeFromSuperview];
    [pageArea addSubview:page];
  }

  shownPageIndex = index;
}

/*
  The page that is wanted is brought forward.
*/
- (void)showPage:(NSString *)page
{
  if (!page)
    page = @"player";

  NSInteger index = (NSInteger)[pageIds indexOfObject:page];
  if (index == (NSInteger)NSNotFound)
    index = 0;

  [pageList selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)index]
         byExtendingSelection:NO];
  [pageList scrollRowToVisible:index];
  [self showPageAtIndex:index];
}

/*
  The values of the options are put into the controls.
*/
- (void)readOptions
{
  if (!skinConfig)
    return;

  if (alwaysOnTop)
    [alwaysOnTop setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "alwaysontop", false) ?
     NSControlStateValueOn : NSControlStateValueOff];

  if (doubleSize)
    [doubleSize setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "dsize", false) ?
     NSControlStateValueOn : NSControlStateValueOff];

  if (timeLeft)
    [timeLeft setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "timeleft", false) ?
     NSControlStateValueOn : NSControlStateValueOff];

  if (shuffle)
    [shuffle setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "shuffle", false) ?
     NSControlStateValueOn : NSControlStateValueOff];

  if (repeat)
    [repeat setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "repeat", false) ?
     NSControlStateValueOn : NSControlStateValueOff];

  if (oldSchoolButtons)
    [oldSchoolButtons setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "oldschoolbuttons", false) ?
     NSControlStateValueOn : NSControlStateValueOff];

  if (randomSkin)
    [randomSkin setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "randomskin", false) ?
     NSControlStateValueOn : NSControlStateValueOff];

  if (songNumber)
    [songNumber setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "dotitlenum", true) ?
     NSControlStateValueOn : NSControlStateValueOff];

  if (manualAdvance)
    [manualAdvance setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "pladv", true) ?
     NSControlStateValueOff : NSControlStateValueOn];

  if (equalizerDoubleSize)
    [equalizerDoubleSize setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "eqdsize", true) ?
     NSControlStateValueOn : NSControlStateValueOff];

  if (skinFont)
    [skinFont setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "bifont", false) ?
     NSControlStateValueOn : NSControlStateValueOff];

  if (noMouseWheel)
    [noMouseWheel setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "nomwheel", false) ?
     NSControlStateValueOn : NSControlStateValueOff];

  if (recycleBin)
    [recycleBin setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "playlist_recyclebin", true) ?
     NSControlStateValueOn : NSControlStateValueOff];

  if (numbersInPlaylist)
    [numbersInPlaylist setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "shownumsinpl", true) ?
     NSControlStateValueOn : NSControlStateValueOff];

  if (zeroPadNumbers)
    [zeroPadNumbers setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "zeropadplnum", false) ?
     NSControlStateValueOn : NSControlStateValueOff];

  /* the windows of the player are put against each other */
  if (snapWindows)
    [snapWindows setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "snap", true) ?
     NSControlStateValueOn : NSControlStateValueOff];

  if (snapLength)
    [snapLength setStringValue:[NSString stringWithFormat:@"%d",
                               skinConfig->getInt(SETTINGS_SECTION_PLAYER, "snaplen", 10)]];

  /* the tips of the windows of the player are shown */
  if (tooltips)
    [tooltips setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "ttips", false) ?
     NSControlStateValueOn : NSControlStateValueOff];

  /* the pointers of the mouse are the ones of the skin */
  if (skinnedCursors)
    [skinnedCursors setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "usecursors", true) ?
     NSControlStateValueOn : NSControlStateValueOff];

  /* the bar of the title of the windows is dimmed when they are not in
     front */
  if (dimTitleBar)
    [dimTitleBar setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "hilite", true) ?
     NSControlStateValueOn : NSControlStateValueOff];

  /* the bar of the buttons at the left of the window of the player */
  if (showClutterBar)
    [showClutterBar setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "clutterbar", true) ?
     NSControlStateValueOn : NSControlStateValueOff];

  /* the player comes to the front when files are dropped on it */
  if (dropAlwaysOnTop)
    [dropAlwaysOnTop setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "dropaotfs", true) ?
     NSControlStateValueOn : NSControlStateValueOff];

  /* the player is in the network or it is not */
  if (internetMode)
  {
    int mode = skinConfig->getInt(SETTINGS_SECTION_NETWORK, "inetmode", 0);
    if (mode < 0) mode = 0;
    if (mode > 2) mode = 2;
    [internetMode selectItemAtIndex:mode];
  }

  /* the place of the network that the songs come through */
  if (proxyField)
  {
    wchar_t wide[256];
    skinConfig->getString(SETTINGS_SECTION_NETWORK, "proxy", wide,
                          (int)(sizeof(wide) / sizeof(wide[0])), L"");
    [proxyField setStringValue:WinampStringFromWide(wide, wcslen(wide))];
  }

  /* the player looks for a version of itself that is newer */
  if (checkForUpdates)
    [checkForUpdates setState:skinConfig->getBool(SETTINGS_SECTION_NETWORK, "newverchk", true) ?
     NSControlStateValueOn : NSControlStateValueOff];

  /* the way the list of the songs is written */
  if (playlistFontSize)
    [playlistFontSize setStringValue:[NSString stringWithFormat:@"%d",
                                     skinConfig->getInt(SETTINGS_SECTION_PLAYER, "pe_fontsize", 12)]];

  if (playlistCustomFont)
    [playlistCustomFont setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "custom_plfont", false) ?
     NSControlStateValueOn : NSControlStateValueOff];

  if (playlistFreeSize)
    [playlistFreeSize setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "freesize", false) ?
     NSControlStateValueOn : NSControlStateValueOff];

  if (playlistFontName)
  {
    wchar_t wide[64];
    skinConfig->getString(SETTINGS_SECTION_PLAYER, "playlist_custom_font", wide, 64, L"Arial");
    [playlistFontName setStringValue:WinampStringFromWide(wide, wcslen(wide))];
  }

  if (playlistDirection)
  {
    int direction = skinConfig->getInt(SETTINGS_SECTION_PLAYER, "pe_direction", 0);
    if (direction < 0) direction = 0;
    if (direction > 2) direction = 0;
    [playlistDirection selectItemAtIndex:(NSInteger)direction];
  }

  if (playlistScrollSize)
    [playlistScrollSize setStringValue:[NSString stringWithFormat:@"%d",
                                       skinConfig->getInt(SETTINGS_SECTION_PLAYER, "plscrollsize", 1)]];

  if (playlistWheelDouble)
    [playlistWheelDouble setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "plmw2xscroll", true) ?
     NSControlStateValueOn : NSControlStateValueOff];

  if (shuffleMorphRate)
  {
    int rate = skinConfig->getInt(SETTINGS_SECTION_PLAYER, "shuffle_morph_rate", 50);
    if (rate < 0) rate = 0;
    if (rate > 50) rate = 50;
    [shuffleMorphRate setDoubleValue:rate];
  }

  if (sortFilesByName)
    [sortFilesByName setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "sort_files_by_name", false) ?
     NSControlStateValueOn : NSControlStateValueOff];

  /* the options of the window of the video */
  if (videoEnabled)
    [videoEnabled setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "video_enabled", true) ?
     NSControlStateValueOn : NSControlStateValueOff];

  if (videoAutoOpen)
    [videoAutoOpen setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "video_autoopen", true) ?
     NSControlStateValueOn : NSControlStateValueOff];

  if (videoAutoClose)
    [videoAutoClose setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "video_autoclose", true) ?
     NSControlStateValueOn : NSControlStateValueOff];

  if (videoStopClose)
    [videoStopClose setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "video_stopclose", true) ?
     NSControlStateValueOn : NSControlStateValueOff];

  /* the way the bands of the spectrum are drawn */
  {
    int fire = skinConfig->getInt(SETTINGS_SECTION_PLAYER, "safire", 4);

    int mode = skinConfig->getInt(SETTINGS_SECTION_PLAYER, "analysermode", 1);
    if (mode < 0) mode = 0;
    if (mode > 2) mode = 1;

    [analyserModeButtons[0] setState:mode == 1 ? NSControlStateValueOn : NSControlStateValueOff];
    [analyserModeButtons[1] setState:mode == 2 ? NSControlStateValueOn : NSControlStateValueOff];
    [analyserModeButtons[2] setState:mode == 0 ? NSControlStateValueOn : NSControlStateValueOff];

    int style = fire & 3;
    [analyserStyleButtons[0] setState:style == 0 ? NSControlStateValueOn : NSControlStateValueOff];
    [analyserStyleButtons[1] setState:style == 1 ? NSControlStateValueOn : NSControlStateValueOff];
    [analyserStyleButtons[2] setState:style == 2 ? NSControlStateValueOn : NSControlStateValueOff];

    int wide = (fire >> 5) & 1;
    [analyserWidthButtons[0] setState:wide ? NSControlStateValueOff : NSControlStateValueOn];
    [analyserWidthButtons[1] setState:wide ? NSControlStateValueOn : NSControlStateValueOff];

    int scope = (fire >> 2) & 3;
    [oscilloscopeStyleButtons[0] setState:scope == 0 ? NSControlStateValueOn : NSControlStateValueOff];
    [oscilloscopeStyleButtons[1] setState:scope == 1 ? NSControlStateValueOn : NSControlStateValueOff];
    [oscilloscopeStyleButtons[2] setState:scope == 2 ? NSControlStateValueOn : NSControlStateValueOff];

    [analyserPeaksButton setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "sa_peaks", true) ?
     NSControlStateValueOn : NSControlStateValueOff];

    [analyserFalloffSlider setDoubleValue:skinConfig->getInt(SETTINGS_SECTION_PLAYER, "safalloff", 2)];
    [analyserPeakFalloffSlider setDoubleValue:skinConfig->getInt(SETTINGS_SECTION_PLAYER, "sa_peak_falloff", 1)];
  }

  /* the plugin of the visualiser that is used */
  if (visPluginButton)
  {
    wchar_t plugin[512];
    skinConfig->getString(SETTINGS_SECTION_PLAYER, "vis_plugin", plugin, 512, L"");

    std::string narrow;
    for (size_t at = 0; plugin[at]; at++)
      narrow += (char)(plugin[at] & 0xFF);

    NSInteger at = [visPluginButton indexOfItemWithTitle:NSStringFromUtf8(narrow)];

    [visPluginButton selectItemAtIndex:at < 0 ? 0 : at];
  }

  if (videoAutoFullscreen)
    [videoAutoFullscreen setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "video_autofs", false) ?
     NSControlStateValueOn : NSControlStateValueOff];

  if (videoRemoveFullscreen)
    [videoRemoveFullscreen setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "video_removefs", true) ?
     NSControlStateValueOn : NSControlStateValueOff];

  if (videoFlip)
    [videoFlip setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "video_fliprgb", false) ?
     NSControlStateValueOn : NSControlStateValueOff];

  if (videoUpdateSize)
    [videoUpdateSize setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "video_updsize", false) ?
     NSControlStateValueOn : NSControlStateValueOff];

  if (videoAlbumArt)
    [videoAlbumArt setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "video_albumart", true) ?
     NSControlStateValueOn : NSControlStateValueOff];

  /* the file types */
  if (enqueueOnDoubleClick)
    [enqueueOnDoubleClick setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "enqueue_on_double_click", true) ?
     NSControlStateValueOn : NSControlStateValueOff];

  /* the picture of the player at the start */
  if (splashScreen)
    [splashScreen setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "splash", false) ?
     NSControlStateValueOn : NSControlStateValueOff];

  /* the file types */
  if (enqueueOnDoubleClick)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "enqueue_on_double_click",
                    [enqueueOnDoubleClick state] == NSControlStateValueOn);

  /* the sound of the player */
  if (forceMono)
    [forceMono setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "force_mono", false) ?
     NSControlStateValueOn : NSControlStateValueOff];

  /* the gain of the song */
  if (replayGain)
    [replayGain setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "replaygain", false) ?
     NSControlStateValueOn : NSControlStateValueOff];

  if (replayGainSource)
    [replayGainSource selectItemAtIndex:
      skinConfig->getInt(SETTINGS_SECTION_PLAYER, "replaygain_source", 0)];

  if (replayGainPreferredOnly)
    [replayGainPreferredOnly setState:
      skinConfig->getBool(SETTINGS_SECTION_PLAYER, "replaygain_preferred_only", false) ?
     NSControlStateValueOn : NSControlStateValueOff];

  if (replayGainNonRg)
    [replayGainNonRg setStringValue:
      [NSString stringWithFormat:@"%.1f",
        skinConfig->getInt(SETTINGS_SECTION_PLAYER, "replaygain_non_rg_gain", 0) / 1000.0]];

  if (replayGainPreamp)
    [replayGainPreamp setStringValue:
      [NSString stringWithFormat:@"%.1f",
        skinConfig->getInt(SETTINGS_SECTION_PLAYER, "replaygain_preamp", 0) / 1000.0]];

  if (threadPriority)
  {
    int priority = skinConfig->getInt(SETTINGS_SECTION_PLAYER, "thread_priority", 2);
    if (priority < 0) priority = 0;
    if (priority > 2) priority = 2;
    [threadPriority selectItemAtIndex:(NSInteger)priority];
  }

  /* the file types */
  if (enqueueOnDoubleClick)
    [enqueueOnDoubleClick setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "enqueue_on_double_click", true) ?
     NSControlStateValueOn : NSControlStateValueOff];

  /* the file types */
  if (enqueueOnDoubleClick)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "enqueue_on_double_click",
                    [enqueueOnDoubleClick state] == NSControlStateValueOn);

  /* the sound of the player */
  if (forceMono)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "force_mono",
                    [forceMono state] == NSControlStateValueOn);

  /* the gain of the song */
  if (replayGain)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "replaygain",
                    [replayGain state] == NSControlStateValueOn);

  if (replayGainSource)
    skinConfig->setInt(SETTINGS_SECTION_PLAYER, "replaygain_source",
                       (int)[replayGainSource indexOfSelectedItem]);

  if (replayGainPreferredOnly)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "replaygain_preferred_only",
                    [replayGainPreferredOnly state] == NSControlStateValueOn);

  if (replayGainNonRg)
    skinConfig->setInt(SETTINGS_SECTION_PLAYER, "replaygain_non_rg_gain",
                       (int)([replayGainNonRg doubleValue] * 1000.0));

  if (replayGainPreamp)
    skinConfig->setInt(SETTINGS_SECTION_PLAYER, "replaygain_preamp",
                       (int)([replayGainPreamp doubleValue] * 1000.0));

  if (threadPriority)
    skinConfig->setInt(SETTINGS_SECTION_PLAYER, "thread_priority",
                       (int)[threadPriority indexOfSelectedItem]);

  /* the names of the songs */
  if (metadataWhenLoaded)
  {
    int reading = skinConfig->getInt(SETTINGS_SECTION_PLAYER, "metadata_reading", 3);
    if (reading < 0) reading = 0;
    if (reading > 3) reading = 3;

    NSButton *chosen = metadataWhenLoaded;
    if (reading == 1) chosen = metadataWhenPlayed;
    else if (reading == 2) chosen = metadataOnlyWhenPlayed;
    else if (reading == 3) chosen = metadataInBackground;

    [chosen setState:NSControlStateValueOn];
  }

  if (advancedTitleFormat)
    [advancedTitleFormat setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "advanced_title_format", false) ?
     NSControlStateValueOn : NSControlStateValueOff];

  if (titleFormat)
    [titleFormat setStringValue:
      NSStringFromUtf8(skinConfig->getText(SETTINGS_SECTION_PLAYER, "title_format",
                                           "%artist% - %title%"))];

  if (convertUnderscores)
    [convertUnderscores setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "convert_underscores", false) ?
     NSControlStateValueOn : NSControlStateValueOff];

  if (convertPercent20)
    [convertPercent20 setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "convert_percent20", false) ?
     NSControlStateValueOn : NSControlStateValueOff];
}

/*
  The values of the controls are taken out and put into the options.
*/
- (void)writeOptions
{
  if (!skinConfig)
    return;

  if (alwaysOnTop)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "alwaysontop",
                    [alwaysOnTop state] == NSControlStateValueOn);

  if (doubleSize)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "dsize",
                    [doubleSize state] == NSControlStateValueOn);

  if (timeLeft)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "timeleft",
                    [timeLeft state] == NSControlStateValueOn);

  if (shuffle)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "shuffle",
                    [shuffle state] == NSControlStateValueOn);

  if (repeat)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "repeat",
                    [repeat state] == NSControlStateValueOn);

  if (oldSchoolButtons)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "oldschoolbuttons",
                    [oldSchoolButtons state] == NSControlStateValueOn);

  if (randomSkin)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "randomskin",
                    [randomSkin state] == NSControlStateValueOn);

  if (songNumber)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "dotitlenum",
                    [songNumber state] == NSControlStateValueOn);

  if (manualAdvance)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "pladv",
                    [manualAdvance state] != NSControlStateValueOn);

  if (equalizerDoubleSize)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "eqdsize",
                    [equalizerDoubleSize state] == NSControlStateValueOn);

  if (skinFont)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "bifont",
                    [skinFont state] == NSControlStateValueOn);

  if (noMouseWheel)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "nomwheel",
                    [noMouseWheel state] == NSControlStateValueOn);

  if (recycleBin)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "playlist_recyclebin",
                    [recycleBin state] == NSControlStateValueOn);

  if (numbersInPlaylist)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "shownumsinpl",
                    [numbersInPlaylist state] == NSControlStateValueOn);

  /* the windows of the player are put against each other */
  if (snapWindows)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "snap",
                    [snapWindows state] == NSControlStateValueOn);

  if (snapLength)
  {
    int length = [[snapLength stringValue] intValue];
    if (length < 0) length = 0;
    if (length > 100) length = 100;
    skinConfig->setInt(SETTINGS_SECTION_PLAYER, "snaplen", length);
  }

  /* the tips of the windows of the player are shown */
  if (tooltips)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "ttips",
                    [tooltips state] == NSControlStateValueOn);

  /* the pointers of the mouse are the ones of the skin */
  if (skinnedCursors)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "usecursors",
                    [skinnedCursors state] == NSControlStateValueOn);

  /* the bar of the title of the windows is dimmed when they are not in
     front */
  if (dimTitleBar)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "hilite",
                    [dimTitleBar state] == NSControlStateValueOn);

  /* the bar of the buttons at the left of the window of the player */
  if (showClutterBar)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "clutterbar",
                    [showClutterBar state] == NSControlStateValueOn);

  /* the player comes to the front when files are dropped on it */
  if (dropAlwaysOnTop)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "dropaotfs",
                    [dropAlwaysOnTop state] == NSControlStateValueOn);

  /* the player is in the network or it is not */
  if (internetMode)
    skinConfig->setInt(SETTINGS_SECTION_NETWORK, "inetmode",
                       (int)[internetMode indexOfSelectedItem]);

  /* the place of the network that the songs come through */
  if (proxyField)
  {
    std::wstring wide = WinampWideFromString([proxyField stringValue]);
    skinConfig->setString(SETTINGS_SECTION_NETWORK, "proxy", wide.c_str());
  }

  /* the player looks for a version of itself that is newer */
  if (checkForUpdates)
    skinConfig->setBool(SETTINGS_SECTION_NETWORK, "newverchk",
                    [checkForUpdates state] == NSControlStateValueOn);

  if (zeroPadNumbers)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "zeropadplnum",
                    [zeroPadNumbers state] == NSControlStateValueOn);

  /* the way the list of the songs is written */
  if (playlistFontSize)
  {
    int size = [playlistFontSize intValue];
    if (size < 6) size = 6;
    if (size > 36) size = 36;
    skinConfig->setInt(SETTINGS_SECTION_PLAYER, "pe_fontsize", size);
  }

  if (playlistCustomFont)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "custom_plfont",
                    [playlistCustomFont state] == NSControlStateValueOn);

  if (playlistFreeSize)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "freesize",
                    [playlistFreeSize state] == NSControlStateValueOn);

  if (playlistFontName)
  {
    std::wstring wide = WinampWideFromString([playlistFontName stringValue]);
    skinConfig->setString(SETTINGS_SECTION_PLAYER, "playlist_custom_font", wide.c_str());
  }

  if (playlistDirection)
    skinConfig->setInt(SETTINGS_SECTION_PLAYER, "pe_direction", (int)[playlistDirection indexOfSelectedItem]);

  if (playlistScrollSize)
  {
    int size = [playlistScrollSize intValue];
    if (size < 1) size = 1;
    if (size > 100) size = 100;
    skinConfig->setInt(SETTINGS_SECTION_PLAYER, "plscrollsize", size);
  }

  if (playlistWheelDouble)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "plmw2xscroll",
                    [playlistWheelDouble state] == NSControlStateValueOn);

  if (shuffleMorphRate)
    skinConfig->setInt(SETTINGS_SECTION_PLAYER, "shuffle_morph_rate",
                       (int)[shuffleMorphRate doubleValue]);

  if (sortFilesByName)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "sort_files_by_name",
                    [sortFilesByName state] == NSControlStateValueOn);

  /* the options of the window of the video */
  if (videoEnabled)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "video_enabled",
                    [videoEnabled state] == NSControlStateValueOn);

  if (videoAutoOpen)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "video_autoopen",
                    [videoAutoOpen state] == NSControlStateValueOn);

  if (videoAutoClose)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "video_autoclose",
                    [videoAutoClose state] == NSControlStateValueOn);

  if (videoStopClose)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "video_stopclose",
                    [videoStopClose state] == NSControlStateValueOn);

  /* the way the bands of the spectrum are drawn */
  {
    int mode = 0;
    if ([analyserModeButtons[0] state] == NSControlStateValueOn)
      mode = 1;
    else if ([analyserModeButtons[1] state] == NSControlStateValueOn)
      mode = 2;

    skinConfig->setInt(SETTINGS_SECTION_PLAYER, "analysermode", mode);

    int style = 0;
    if ([analyserStyleButtons[1] state] == NSControlStateValueOn)
      style = 1;
    else if ([analyserStyleButtons[2] state] == NSControlStateValueOn)
      style = 2;

    int wide = [analyserWidthButtons[1] state] == NSControlStateValueOn ? 1 : 0;

    int scope = 0;
    if ([oscilloscopeStyleButtons[1] state] == NSControlStateValueOn)
      scope = 1;
    else if ([oscilloscopeStyleButtons[2] state] == NSControlStateValueOn)
      scope = 2;

    skinConfig->setInt(SETTINGS_SECTION_PLAYER, "safire",
                       style | (scope << 2) | (wide << 5));

    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "sa_peaks",
                        [analyserPeaksButton state] == NSControlStateValueOn);

    skinConfig->setInt(SETTINGS_SECTION_PLAYER, "safalloff",
                       (int)[analyserFalloffSlider doubleValue]);
    skinConfig->setInt(SETTINGS_SECTION_PLAYER, "sa_peak_falloff",
                       (int)[analyserPeakFalloffSlider doubleValue]);
  }

  if (splashScreen)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "splash",
                         [splashScreen state] == NSControlStateValueOn);

  if (videoAutoFullscreen)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "video_autofs",
                    [videoAutoFullscreen state] == NSControlStateValueOn);

  if (videoRemoveFullscreen)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "video_removefs",
                    [videoRemoveFullscreen state] == NSControlStateValueOn);

  if (videoFlip)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "video_fliprgb",
                    [videoFlip state] == NSControlStateValueOn);

  if (videoUpdateSize)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "video_updsize",
                    [videoUpdateSize state] == NSControlStateValueOn);

  if (videoAlbumArt)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "video_albumart",
                    [videoAlbumArt state] == NSControlStateValueOn);

  /* the file types */
  if (enqueueOnDoubleClick)
    [enqueueOnDoubleClick setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "enqueue_on_double_click", true) ?
     NSControlStateValueOn : NSControlStateValueOff];

  /* the file types */
  if (enqueueOnDoubleClick)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "enqueue_on_double_click",
                    [enqueueOnDoubleClick state] == NSControlStateValueOn);

  /* the sound of the player */
  if (forceMono)
    [forceMono setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "force_mono", false) ?
     NSControlStateValueOn : NSControlStateValueOff];

  /* the gain of the song */
  if (replayGain)
    [replayGain setState:skinConfig->getBool(SETTINGS_SECTION_PLAYER, "replaygain", false) ?
     NSControlStateValueOn : NSControlStateValueOff];

  if (replayGainSource)
    [replayGainSource selectItemAtIndex:
      skinConfig->getInt(SETTINGS_SECTION_PLAYER, "replaygain_source", 0)];

  if (replayGainPreferredOnly)
    [replayGainPreferredOnly setState:
      skinConfig->getBool(SETTINGS_SECTION_PLAYER, "replaygain_preferred_only", false) ?
     NSControlStateValueOn : NSControlStateValueOff];

  if (replayGainNonRg)
    [replayGainNonRg setStringValue:
      [NSString stringWithFormat:@"%.1f",
        skinConfig->getInt(SETTINGS_SECTION_PLAYER, "replaygain_non_rg_gain", 0) / 1000.0]];

  if (replayGainPreamp)
    [replayGainPreamp setStringValue:
      [NSString stringWithFormat:@"%.1f",
        skinConfig->getInt(SETTINGS_SECTION_PLAYER, "replaygain_preamp", 0) / 1000.0]];

  if (threadPriority)
  {
    int priority = skinConfig->getInt(SETTINGS_SECTION_PLAYER, "thread_priority", 2);
    if (priority < 0) priority = 0;
    if (priority > 2) priority = 2;
    [threadPriority selectItemAtIndex:(NSInteger)priority];
  }

  /* the names of the songs */
  if (metadataWhenLoaded)
  {
    int reading = 0;
    if ([metadataWhenPlayed state] == NSControlStateValueOn)
      reading = 1;
    else if ([metadataOnlyWhenPlayed state] == NSControlStateValueOn)
      reading = 2;
    else if ([metadataInBackground state] == NSControlStateValueOn)
      reading = 3;

    skinConfig->setInt(SETTINGS_SECTION_PLAYER, "metadata_reading", reading);
  }

  if (advancedTitleFormat)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "advanced_title_format",
                    [advancedTitleFormat state] == NSControlStateValueOn);

  if (titleFormat)
  {
    const char *format = [titleFormat stringValue].UTF8String;
    skinConfig->setText(SETTINGS_SECTION_PLAYER, "title_format", format ? format : "");
  }

  if (convertUnderscores)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "convert_underscores",
                    [convertUnderscores state] == NSControlStateValueOn);

  if (convertPercent20)
    skinConfig->setBool(SETTINGS_SECTION_PLAYER, "convert_percent20",
                    [convertPercent20 state] == NSControlStateValueOn);
}

/*
  The plugins of the player are looked for in the folder of them, and the
  ones that read the songs and write the sound are put into the lists of the
  page.
*/
- (void)readPlugins
{
  plugins.clear();

  if (!pluginDirectory)
  {
    if (preferencesDelegate)
      pluginDirectory = [preferencesDelegate preferencesPluginDirectory];
  }

  if (!pluginDirectory)
    return;

  /* the plugins of the player are looked for in the folder of them */
  NSString *directory = [pluginDirectory stringByExpandingTildeInPath];

  std::wstring wide = WinampWideFromString(directory);

  std::vector<std::wstring> names;
  PluginNames(wide.c_str(), names);

  for (size_t name = 0; name < names.size(); name++)
  {
    std::string narrow;
    for (size_t letter = 0; letter < names[name].size(); letter++)
      narrow += (char)(names[name][letter] & 0xFF);

    plugins.push_back(narrow);
  }

  /* the plugins that are in use are put into the lists of the page */
  for (int which = 0; which < 2; which++)
  {
    NSPopUpButton *button = which ? outputPlugin : inputPlugin;
    if (!button)
      continue;

    [button removeAllItems];

    for (size_t at = 0; at < plugins.size(); at++)
      [button addItemWithTitle:NSStringFromUtf8(plugins[at])];

    /* the plugin that is in use is the one that is chosen */
    wchar_t wide[256];
    wide[0] = 0;
    if (skinConfig)
      skinConfig->getString(SETTINGS_SECTION_PLAYER,
                            which ? "outputplugin" : "inputplugin",
                            wide, 256, L"");

    NSString *chosen = nil;
    if (wide[0])
    {
      std::string narrow;
      for (size_t at = 0; at < wcslen(wide); at++)
        narrow += (char)(wide[at] & 0xFF);

      chosen = NSStringFromUtf8(narrow);
    }
    else
      chosen = which ? @"out_coreaudio" : @"in_mac";

    [button selectItemWithTitle:chosen];
  }
}

/*
  The plugin that is chosen is written into the options of the player.
*/
- (void)writePlugins
{
  if (!skinConfig)
    return;

  for (int which = 0; which < 2; which++)
  {
    NSPopUpButton *button = which ? outputPlugin : inputPlugin;
    if (!button)
      continue;

    NSString *chosen = [button titleOfSelectedItem];
    if (!chosen)
      continue;

    std::wstring wide = WinampWideFromString(chosen);

    skinConfig->setString(SETTINGS_SECTION_PLAYER,
                          which ? "outputplugin" : "inputplugin", wide.c_str());
  }
}

/*
  The plugin that is chosen is told to the player.
*/
- (void)pluginChanged:(id)sender
{
  [self writePlugins];
}

/*
  The libraries of the sound effects are read.  The one that is in use is
  the one that is chosen.
*/
- (void)readDspPlugins
{
  if (!dspPlugin)
    return;

  [dspPlugin removeAllItems];
  [dspPlugin addItemWithTitle:@"None"];

  NSArray *names = nil;
  if (preferencesDelegate)
    names = [preferencesDelegate preferencesDspPluginNames];

  for (NSString *name in names)
    [dspPlugin addItemWithTitle:name];

  wchar_t wide[256];
  wide[0] = 0;
  if (skinConfig)
    skinConfig->getString(SETTINGS_SECTION_PLAYER, "dspplugin", wide, 256, L"");

  NSString *chosen = @"None";
  if (wide[0])
  {
    std::string narrow;
    for (size_t at = 0; at < wcslen(wide); at++)
      narrow += (char)(wide[at] & 0xFF);

    chosen = NSStringFromUtf8(narrow);
  }

  [dspPlugin selectItemWithTitle:chosen];
}

/*
  The library of the sound effects that is chosen is written into the
  options of the player.
*/
- (void)writeDspPlugin
{
  if (!skinConfig || !dspPlugin)
    return;

  NSString *chosen = [dspPlugin titleOfSelectedItem];
  if (!chosen)
    return;

  std::wstring wide = WinampWideFromString(chosen);

  skinConfig->setString(SETTINGS_SECTION_PLAYER, "dspplugin", wide.c_str());
}

/*
  The plugin of the sound effects that is chosen is told to the player.
*/
- (void)dspPluginChanged:(id)sender
{
  [self writeDspPlugin];

  if (preferencesDelegate)
    [preferencesDelegate preferencesDidSetDspPlugin:[dspPlugin titleOfSelectedItem]];
}

/*
  The plugin of the sound effects is told to show its own window.
*/
- (void)configureDspPlugin:(id)sender
{
  if (preferencesDelegate)
    [preferencesDelegate preferencesDidConfigurePlugin:@"dsp"];
}

/*
  The plugin that reads the songs is told to show its own window.
*/
- (void)configureInputPlugin:(id)sender
{
  if (preferencesDelegate)
    [preferencesDelegate preferencesDidConfigurePlugin:@"input"];
}

/*
  The plugin of the input is told to show its own window of information
  about it.
*/
- (void)aboutInputPlugin:(id)sender
{
  if (preferencesDelegate)
    [preferencesDelegate preferencesDidShowPluginAbout:@"input"];
}

/*
  The plugin that writes the sound is told to show its own window of
  information about it.
*/
- (void)aboutOutputPlugin:(id)sender
{
  if (preferencesDelegate)
    [preferencesDelegate preferencesDidShowPluginAbout:@"output"];
}

/*
  The plugin that writes the sound is told to show its own window.
*/
- (void)configureOutputPlugin:(id)sender
{
  if (preferencesDelegate)
    [preferencesDelegate preferencesDidConfigurePlugin:@"output"];
}

/*
  The file types have changed: the player is told about it.
*/
- (void)fileTypesOptionChanged:(id)sender
{
  [self writeOptions];

  if (preferencesDelegate)
    [preferencesDelegate preferencesDidSetFileTypesOptions];
}

/*
  The sound of the player has changed: the player is told about it.
*/
- (void)playbackOptionChanged:(id)sender
{
  [self writeOptions];

  if (preferencesDelegate)
    [preferencesDelegate preferencesDidSetPlaybackOptions];
}

/*
  The way the sound is shown has changed: the player is told about it.
*/
- (void)visualisationOptionChanged:(id)sender
{
  [self writeOptions];

  if (preferencesDelegate)
    [preferencesDelegate preferencesDidSetVisualisationOptions];
}

/*
  Another plugin of the visualiser is chosen: the player is told about it.
*/
- (void)visPluginChanged:(id)sender
{
  [self writeOptions];

  if (!skinPlayer)
    return;

  NSInteger at = [visPluginButton indexOfSelectedItem];
  if (at < 0 || (size_t)at >= [visPluginNames count])
    return;

  NSString *name = [visPluginNames objectAtIndex:at];

  std::wstring wide;

  /* the first one of the list is the analyser of the player itself */
  if (at > 0)
    wide = WideFromUtf8([name UTF8String]);

  skinPlayer->setVisPlugin(wide.c_str());

  if (skinConfig)
    skinConfig->setString(SETTINGS_SECTION_PLAYER, "vis_plugin", wide.c_str());
}

/*
  The names of the songs have changed: the player is told about it.
*/
- (void)titleOptionChanged:(id)sender
{
  [self writeOptions];

  if (preferencesDelegate)
    [preferencesDelegate preferencesDidSetTitleOptions];
}

/*
  The format of the names of the songs goes back to the one of the client of
  windows.
*/
- (void)defaultTitleFormat:(id)sender
{
  [titleFormat setStringValue:@"%artist% - %title%"];

  [self titleOptionChanged:sender];
}

/*
  The words of the format of the names of the songs are told.
*/
- (void)helpTitleFormat:(id)sender
{
  NSAlert *alert = [[NSAlert alloc] init];
  [alert setMessageText:@"The words of the format"];
  [alert setInformativeText:
    @"The names of the tags of the song are put in the place of the words of the format:\n\n"
    @"%artist%  %albumartist%  %title%  %album%  %track%  %disc%  %year%\n"
    @"%genre%  %comment%  %composer%  %publisher%  %rating%  %bpm%  %filename%"];
  [alert addButtonWithTitle:@"OK"];
  [alert runModal];
}

/*
  A box that is checked tells the player about it.
*/
- (void)optionChanged:(id)sender
{
  [self writeOptions];

  if (!preferencesDelegate)
    return;

  if (sender == alwaysOnTop)
    [preferencesDelegate preferencesDidSetOption:kOptionAlwaysOnTop
                              enabled:[alwaysOnTop state] == NSControlStateValueOn];
  else if (sender == doubleSize)
    [preferencesDelegate preferencesDidSetOption:kOptionDoubleSize
                              enabled:[doubleSize state] == NSControlStateValueOn];
  else if (sender == timeLeft)
    [preferencesDelegate preferencesDidSetOption:kOptionTimeLeft
                              enabled:[timeLeft state] == NSControlStateValueOn];
  else if (sender == shuffle)
    [preferencesDelegate preferencesDidSetOption:kOptionShuffle
                              enabled:[shuffle state] == NSControlStateValueOn];
  else if (sender == repeat)
    [preferencesDelegate preferencesDidSetOption:kOptionRepeat
                              enabled:[repeat state] == NSControlStateValueOn];
  else if (sender == oldSchoolButtons)
    [preferencesDelegate preferencesDidSetOption:kOptionOldSchoolButtons
                              enabled:[oldSchoolButtons state] == NSControlStateValueOn];
  else if (sender == songNumber)
    [preferencesDelegate preferencesDidSetOption:kOptionSongNumber
                              enabled:[songNumber state] == NSControlStateValueOn];
  else if (sender == manualAdvance)
    [preferencesDelegate preferencesDidSetOption:kOptionManualAdvance
                              enabled:[manualAdvance state] == NSControlStateValueOn];
  else if (sender == equalizerDoubleSize)
    [preferencesDelegate preferencesDidSetOption:kOptionEqualizerDoubleSize
                              enabled:[equalizerDoubleSize state] == NSControlStateValueOn];
  else if (sender == skinFont)
    [preferencesDelegate preferencesDidSetOption:kOptionSkinFont
                              enabled:[skinFont state] == NSControlStateValueOn];
  else if (sender == playlistFontSize || sender == playlistCustomFont ||
           sender == playlistFontName || sender == playlistDirection ||
           sender == playlistScrollSize || sender == playlistWheelDouble ||
           sender == playlistFreeSize || sender == shuffleMorphRate)
    [preferencesDelegate preferencesDidSetPlaylistOptions];
  else if (sender == analyserModeButtons[0] || sender == analyserModeButtons[1] ||
           sender == analyserModeButtons[2] || sender == analyserStyleButtons[0] ||
           sender == analyserStyleButtons[1] || sender == analyserStyleButtons[2] ||
           sender == analyserWidthButtons[0] || sender == analyserWidthButtons[1] ||
           sender == oscilloscopeStyleButtons[0] || sender == oscilloscopeStyleButtons[1] ||
           sender == oscilloscopeStyleButtons[2] || sender == analyserPeaksButton ||
           sender == analyserFalloffSlider || sender == analyserPeakFalloffSlider)
    [preferencesDelegate preferencesDidSetVisualisationOptions];
  else if (sender == snapWindows || sender == snapLength)
    [preferencesDelegate preferencesDidSetOption:kOptionSnap
                              enabled:snapWindows ? [snapWindows state] == NSControlStateValueOn : YES];
  else if (sender == tooltips)
    [preferencesDelegate preferencesDidSetOption:kOptionTooltips
                              enabled:[tooltips state] == NSControlStateValueOn];
  else if (sender == skinnedCursors)
    [preferencesDelegate preferencesDidSetOption:kOptionSkinnedCursors
                              enabled:[skinnedCursors state] == NSControlStateValueOn];
  else if (sender == dimTitleBar)
    [preferencesDelegate preferencesDidSetOption:kOptionDimTitleBar
                              enabled:[dimTitleBar state] == NSControlStateValueOn];
  else if (sender == showClutterBar)
    [preferencesDelegate preferencesDidSetOption:kOptionClutterBar
                              enabled:[showClutterBar state] == NSControlStateValueOn];
  else if (sender == dropAlwaysOnTop)
    [preferencesDelegate preferencesDidSetOption:kOptionDropAlwaysOnTop
                              enabled:[dropAlwaysOnTop state] == NSControlStateValueOn];
  else if (sender == internetMode || sender == proxyField || sender == checkForUpdates)
    [preferencesDelegate preferencesDidSetNetworkOptions];
  else if (sender == videoEnabled || sender == videoAutoOpen ||
           sender == videoAutoClose || sender == videoStopClose ||
           sender == videoUpdateSize || sender == videoAutoFullscreen ||
           sender == videoRemoveFullscreen || sender == videoFlip ||
           sender == videoAlbumArt)
    [preferencesDelegate preferencesDidSetVideoOptions];
}

/*
  The directory the skins are in is read out of the options.  It is in
  the directory of the settings of the player when it is not named.
*/
- (NSString *)skinsDirectoryPath
{
  if (skinConfig)
  {
    wchar_t wide[1024];
    skinConfig->getString(SETTINGS_SECTION_PLAYER, "skinsdirectory", wide, 1024, L"");

    if (wide[0])
    {
      NSString *path = WinampStringFromWide(wide, wcslen(wide));
      if (path)
        return path;
    }
  }

  /* the skins are in a directory of their own, in the directory of the
     settings of the player */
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

  return [NSString stringWithUTF8String:Utf8FromWide(directory).c_str()];
}

/*
  The skins of the directory are looked for and put into the list.
*/
- (void)readSkins
{
  skinsDirectory = [self skinsDirectoryPath];

  /* the place the skins are looked for in is shown, so that it is known */
  [skinsDirectoryField setStringValue:skinsDirectory ? skinsDirectory : @""];

  skins.clear();

  std::wstring wide;
  NSString *path = skinsDirectory;
  if (path)
    wide = WideFromUtf8(path.fileSystemRepresentation);

  /* the skin that is built into the player is the first of the list */
  std::wstring builtin;
  if (skinPlayer)
  {
    const wchar_t *builtinDirectory = skinPlayer->getBuiltinDirectory();
    if (builtinDirectory)
      builtin = builtinDirectory;
  }

  skins = SkinListWithDefault(wide.c_str(), builtin.c_str());

  [skinList reloadData];

  /* the skin that is in use is chosen in the list */
  if (skinPlayer)
  {
    const wchar_t *current = skinPlayer->getSkinDirectory();

    for (size_t i = 0; i < skins.size(); i++)
    {
      if (current && !wcscmp(current, skins[i].directory.c_str()))
      {
        [skinList selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)i] byExtendingSelection:NO];
        break;
      }
    }
  }

  [self showSkinInformation];
}

/*
  What is written about the skin that is in use is put into the window.
*/
- (void)showSkinInformation
{
  if (!skinInformation)
    return;

  NSString *text = @"";

  if (skinPlayer)
  {
    const wchar_t *directory = skinPlayer->getSkinDirectory();
    if (directory && directory[0])
    {
      std::string path = Utf8FromWide(directory);

      /* the name of the skin is the name of the directory that is at the
         end of it */
      std::string name = path;
      size_t at = name.find_last_of('/');
      if (at != std::string::npos)
        name = name.substr(at + 1);

      SkinInfo info = SkinReadInfo(directory, name);

      text = [NSString stringWithFormat:@"%@\n%@\n%@",
              [NSString stringWithUTF8String:info.name.c_str()],
              [NSString stringWithUTF8String:info.author.c_str()],
              [NSString stringWithUTF8String:info.comment.c_str()]];
    }
  }

  [skinInformation setString:text];
}

/*
  The skin that is chosen in the list is taken.
*/
- (void)chooseSkin
{
  NSInteger row = [skinList selectedRow];
  if (row < 0 || (size_t)row >= skins.size())
    return;

  const SkinInfo &info = skins[(size_t)row];

  /* the skin that is in use is not taken again */
  if (skinPlayer)
  {
    const wchar_t *current = skinPlayer->getSkinDirectory();
    if (current && !wcscmp(current, info.directory.c_str()))
    {
      [self showSkinInformation];
      return;
    }
  }

  if (preferencesDelegate)
  {
    /*
      The archive is taken from the file of it, and the skin of a
      directory from the directory of it.
    */
    const wchar_t *path = info.type == SKIN_TYPE_ARCHIVE ? info.file.c_str()
                                                          : info.directory.c_str();

    NSString *directory = [NSString stringWithUTF8String:Utf8FromWide(path).c_str()];
    if (!directory)
      return;

    [preferencesDelegate preferencesDidChooseSkin:directory];
  }

  /*
    The list is read again, for the row of the skin that is in use is
    chosen again in it.
  */
  [self readSkins];

  [self showSkinInformation];
}

/*
  The directory the skins are in is chosen with a panel of the system.
*/
- (void)chooseSkinsDirectory
{
  NSOpenPanel *panel = [NSOpenPanel openPanel];
  [panel setCanChooseFiles:NO];
  [panel setCanChooseDirectories:YES];
  [panel setAllowsMultipleSelection:NO];
  [panel setMessage:@"Choose the directory of the skins"];
  [panel setDirectoryURL:[NSURL fileURLWithPath:skinsDirectory isDirectory:YES]];

  if ([panel runModal] != NSModalResponseOK)
    return;

  NSURL *url = [panel URL];
  if (!url)
    return;

  skinsDirectory = [url path];
  if (!skinsDirectory)
    return;

  if (skinConfig)
  {
    NSString *path = skinsDirectory;
    std::wstring wide = WideFromUtf8(path.fileSystemRepresentation);

    skinConfig->setString(SETTINGS_SECTION_PLAYER, "skinsdirectory", wide.c_str());
  }

  [self readSkins];
}

/*
  The list of the skins and the list of the pages.
*/
- (NSInteger)numberOfRowsInTableView:(NSTableView *)table
{
  if (table == pageList)
    return (NSInteger)pageNames.count;

  return (NSInteger)skins.size();
}

- (id)tableView:(NSTableView *)table objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row
{
  if (table == pageList)
  {
    if (row < 0 || row >= (NSInteger)pageNames.count)
      return nil;

    return pageNames[(size_t)row];
  }

  if (row < 0 || (size_t)row >= skins.size())
    return nil;

  return [NSString stringWithUTF8String:skins[(size_t)row].name.c_str()];
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification
{
  if (notification.object == pageList)
  {
    [self showPageAtIndex:[pageList selectedRow]];
    return;
  }

  /*
    The skin that is chosen in the list is taken at once, the same way the
    client of windows takes it when the choice of it changes.
  */
  [self chooseSkin];
}

@end

/*
  The window of the preferences.  There is one of them, the same way the
  client of windows has one: it is made when it is asked for the first
  time and it is shown again after that, so that asking for it twice
  does not leave two windows of the options on the screen.
*/
static WinampPreferencesWindow *g_preferencesWindow = nil;

/*
  The window of the preferences opens, with the page that is wanted.
*/
NSWindow *WinampShowPreferences(SkinWindow *window, Config *config,
                                id<WinampPreferencesDelegate> delegate, NSString *page)
{
  @autoreleasepool
  {
    if (!g_preferencesWindow)
    {
      g_preferencesWindow =
        [[WinampPreferencesWindow alloc] initWithPlayer:window config:config delegate:delegate];

      if (!g_preferencesWindow)
        return nil;
    }

    /*
      The player is brought to the front first, for a window of an
      application that is not in front does not get the keyboard.
    */
    Wasabi::Std::Wnd::activateApp();

    [g_preferencesWindow showPage:page];
    [g_preferencesWindow makeKeyAndOrderFront:nil];

    return g_preferencesWindow;
  }
}
