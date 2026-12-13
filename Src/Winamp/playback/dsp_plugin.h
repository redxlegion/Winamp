/*
  The plugins of the sound effects of the player.

  The client of windows has plugins that change the sound of the song
  before it is played: they are libraries of their own, with a list of
  effects in them, and the one that is chosen is used on the sound of
  the song.  This port has the same plugins: the libraries are opened
  the same way, and the sound of the song is changed by them the same
  way.
*/

#ifndef NULLSOFT_WINAMP_DSP_PLUGIN_H
#define NULLSOFT_WINAMP_DSP_PLUGIN_H

#include <string>
#include <vector>

/*
  The way the client of windows has the effects of the sound.  The
  library of them has the name of the header at the beginning of it, and
  the header has the way to get to every effect of the library.
*/
struct WinampDspModule
{
  char *description;
  void *hwndParent;
  void *hDllInstance;

  void (*config)(WinampDspModule *module);
  int (*init)(WinampDspModule *module);
  int (*modifySamples)(WinampDspModule *module, short *samples, int count, int bps, int channels, int rate);
  void (*quit)(WinampDspModule *module);

  void *userData;
};

struct WinampDspHeader
{
  int version;
  char *description;
  WinampDspModule *(*getModule)(int which);
  int (*sf)(int key);
};

/* the version of the header of the plugins of the client of windows */
#define WINAMP_DSP_HEADER_VERSION 0x20

class DspPlugin
{
public:
  DspPlugin();
  ~DspPlugin();

  /*
    The libraries of the effects that are in the directory of the
    plugins.  The names of them are the ones that the client of windows
    has: they begin with "DSP_".
  */
  static std::vector<std::string> list(const std::string &directory);

  /* the effect of the library is opened */
  bool open(const std::string &path, int number);

  /* the effect of the library is let go */
  void close();

  bool isOpen() const { return module != nullptr; }

  /* the name of the effect */
  const std::string &getName() const { return name; }

  /* the name of the library of the effect */
  const std::string &getFileName() const { return fileName; }

  /* the sound of the song is changed by the effect */
  int modifySamples(short *samples, int count, int bps, int channels, int rate);

  /* the window of the settings of the effect is shown */
  void configure();

private:
  void *handle;
  WinampDspModule *module;

  std::string name;
  std::string fileName;
};

#endif
