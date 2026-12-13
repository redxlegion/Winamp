/*
  The preferences of the player.

  These are the options that the client of windows has in the window of
  its preferences: the options of the player itself and the skins that
  are installed.
*/

#ifndef NULLSOFT_WINAMP_MAC_PREFERENCES_H
#define NULLSOFT_WINAMP_MAC_PREFERENCES_H

/*
  The headers of the runtime of the objective C come here and not the
  ones of the foundation, for the macros of the foundation get in the way
  of the ones of the api layer of the player.
*/
#include <objc/objc.h>

@class NSString;
@class NSArray;
@class NSWindow;
@protocol NSObject;

class SkinWindow;
class Config;

/*
  The window of the preferences tells the player about the changes that
  are made in it.
*/
@protocol WinampPreferencesDelegate <NSObject>

/* another skin is chosen */
- (void)preferencesDidChooseSkin:(NSString *)directory;

/* an option of the player is turned on or off */
- (void)preferencesDidSetOption:(NSString *)option enabled:(BOOL)enabled;

/* the way the list of the songs is written has changed */
- (void)preferencesDidSetPlaylistOptions;

/*
  The options of the window of the video have changed.
*/
- (void)preferencesDidSetVideoOptions;

/*
  The way the names of the songs are written has changed.
*/
- (void)preferencesDidSetTitleOptions;

/*
  The sound of the player has changed.
*/
- (void)preferencesDidSetPlaybackOptions;
- (void)preferencesDidSetVisualisationOptions;

/*
  The file types have changed.
*/
- (void)preferencesDidSetFileTypesOptions;

/*
  The options of the network have changed: the player is in the network
  or it is not, the place of the network that the songs come through,
  and the looking for a version of the player that is newer.
*/
- (void)preferencesDidSetNetworkOptions;

/* the folder the plugins of the player are in */
- (NSString *)preferencesPluginDirectory;

/*
  The plugin of the input or the plugin of the output is told to show its
  own window.  The name of it is "input" or "output".
*/
- (void)preferencesDidConfigurePlugin:(NSString *)plugin;

/*
  The plugin of the input or the plugin of the output is told to show its
  own window of information about it.  The name of it is "input" or
  "output".
*/
- (void)preferencesDidShowPluginAbout:(NSString *)plugin;

/*
  The plugin of the sound effects is chosen.  The name of the library of
  it is empty when there is none.
*/
- (void)preferencesDidSetDspPlugin:(NSString *)file;

/*
  The libraries of the sound effects that are in the folder of the
  plugins.
*/
- (NSArray *)preferencesDspPluginNames;

@end

/*
  The window of the preferences opens, with the page that is wanted.
  The page is the name of it: "player", "playlist", "skins", "plugins",
  "video", "titles", "playback", "filetypes" or "localization".
*/
NSWindow *WinampShowPreferences(SkinWindow *window, Config *config,
                                id<WinampPreferencesDelegate> delegate,
                                NSString *page);

#endif
