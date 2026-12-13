/*
  The settings of the player.

  These are the settings that the client of windows keeps between the
  runs of the player: the volume and the balance of the sound, the
  switches of the player, the skin, the place of the window, the bands
  of the equalizer and the place of the window of the list of the songs.
*/

#ifndef NULLSOFT_WINAMP_SETTINGS_H
#define NULLSOFT_WINAMP_SETTINGS_H

#include <wchar.h>

class Config;
class SkinWindow;
class Playback;

/* the names of the sections of the file of the settings */
#define SETTINGS_SECTION_PLAYER "Winamp"
#define SETTINGS_SECTION_EQUALIZER "Equalizer"
#define SETTINGS_SECTION_PLAYLIST "Playlist"
#define SETTINGS_SECTION_NETWORK "Network"

/*
  The settings of the player are read out of the file and put into the
  window and the engine of the player.
*/
void LoadSettings(Config &config, SkinWindow *window, Playback *playback);

/*
  The settings of the player are taken out of the window and the engine
  of the player and written into the file.
*/
void SaveSettings(Config &config, SkinWindow *window, Playback *playback,
                  const wchar_t *skinDirectory);

#endif
