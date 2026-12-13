/*
  The plugins of the visualiser of the player.

  A plugin of the visualiser is a library of the system that draws the
  sound of the song in a window of its own.  The interface of it is the
  one of the client of windows (`vis.h`), so that a plugin that is
  written for it works here as well.

  The player keeps the sound of the last moment and gives it to the
  plugin, and the plugin draws it, the same way the client of windows
  does it.
*/

#ifndef NULLSOFT_WINAMP_PLAYBACK_VIS_PLUGIN_H
#define NULLSOFT_WINAMP_PLAYBACK_VIS_PLUGIN_H

#include <string>
#include <vector>

#include <bfc/platform/platform.h>

/* the interface of the plugins of the visualiser of the client of windows */
#include "../VIS.H"

/* the number of the values of the sound that are given to a plugin */
#define VIS_PLUGIN_VALUES 576

class VisPlugin
{
public:
  VisPlugin();
  ~VisPlugin();

  /*
    The names of the plugins of the visualiser that are in the directory
    of the plugins of the player, the same way the client of windows
    keeps them in the directory of the plugins of the visualiser.
  */
  static std::vector<std::wstring> list(const wchar_t *pluginDirectory);

  /* the plugin of the visualiser is taken up */
  bool load(const wchar_t *path);

  bool isLoaded() const { return module != 0; }

  /*
    The plugin is told about the window of the player and about the
    sound that is played, and it makes its own window.
  */
  bool init(HWND parent, int sampleRate, int channels);

  /*
    The sound of the last moment is given to the plugin, and the plugin
    draws it.  The spectrum is the height of the bands of the sound and
    the shape of it is the sound itself, both of them in the scale of
    the client of windows.
  */
  void render(const unsigned char *spectrum, const unsigned char *waveform);

  /* the plugin is let go of */
  void quit();

  /*
    The plugin is told to show its own window of settings, the same way
    the client of windows tells it.
  */
  bool configure();

private:
  /* the library of the system that holds the plugin */
  void *handle;

  /* the plugin itself */
  winampVisModule *module;

  /* the number of the channels of the sound that the plugin wants */
  int spectrumChannels;
  int waveformChannels;
};

#endif
