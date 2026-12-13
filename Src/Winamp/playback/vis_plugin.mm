/*
  The plugins of the visualiser of the player.

  A plugin of the visualiser is a library of the system that draws the
  sound of the song in a window of its own.  The interface of it is the
  one of the client of windows, so that a plugin that is written for it
  works here as well.
*/

#include "vis_plugin.h"

#include <dlfcn.h>
#include <stdio.h>
#include <string.h>

/* the names of the plugins that are in a directory */
#include "playback.h"

/* the name of the file of the plugin of the visualiser */
typedef winampVisHeader *(__cdecl *GetVisHeader)(HWND);

VisPlugin::VisPlugin()
    : handle(0),
      module(0),
      spectrumChannels(0),
      waveformChannels(0)
{
}

VisPlugin::~VisPlugin()
{
  quit();
}

/*
  The names of the plugins of the visualiser that are in the directory of
  the plugins of the player.  They are in a directory of their own, the
  same way the client of windows keeps them.
*/
std::vector<std::wstring> VisPlugin::list(const wchar_t *pluginDirectory)
{
  std::vector<std::wstring> names;

  if (!pluginDirectory || !pluginDirectory[0])
    return names;

  /* the directory of the plugins of the visualiser */
  std::wstring directory(pluginDirectory);
  directory += L"/vis";

  PluginNames(directory.c_str(), names);

  return names;
}

/*
  The plugin of the visualiser is taken up.  The library of the system
  that holds it is opened, and the plugin is asked for itself, the same
  way the client of windows does it.
*/
bool VisPlugin::load(const wchar_t *path)
{
  quit();

  if (!path || !path[0])
    return false;

  std::string narrow;
  for (size_t at = 0; path[at]; at++)
    narrow += (char)(path[at] & 0xFF);

  handle = dlopen(narrow.c_str(), RTLD_NOW | RTLD_LOCAL);
  if (!handle)
    return false;

  GetVisHeader getHeader = (GetVisHeader)dlsym(handle, "winampVisGetHeader");
  if (!getHeader)
  {
    dlclose(handle);
    handle = 0;
    return false;
  }

  winampVisHeader *header = getHeader(0);
  if (!header)
  {
    dlclose(handle);
    handle = 0;
    return false;
  }

  module = header->getModule(0);
  if (!module)
  {
    dlclose(handle);
    handle = 0;
    return false;
  }

  return true;
}

/*
  The plugin is told about the window of the player and about the sound
  that is played, and it makes its own window.
*/
bool VisPlugin::init(HWND parent, int sampleRate, int channels)
{
  if (!module)
    return false;

  module->hwndParent = parent;
  module->hDllInstance = (HINSTANCE)handle;
  module->sRate = sampleRate;
  module->nCh = channels;

  if (module->Init && module->Init(module) != 0)
  {
    /* the plugin did not come up, so it is let go of */
    quit();
    return false;
  }

  /*
    The number of the channels of the sound that the plugin wants is
    said by the plugin itself.
  */
  spectrumChannels = module->spectrumNch;
  waveformChannels = module->waveformNch;

  if (spectrumChannels < 0 || spectrumChannels > 2)
    spectrumChannels = 0;
  if (waveformChannels < 0 || waveformChannels > 2)
    waveformChannels = 0;

  return true;
}

/*
  The sound of the last moment is given to the plugin, and the plugin
  draws it.
*/
void VisPlugin::render(const unsigned char *spectrum, const unsigned char *waveform)
{
  if (!module || !module->Render)
    return;

  for (int channel = 0; channel < spectrumChannels; channel++)
  {
    if (spectrum)
      memcpy(module->spectrumData[channel], spectrum, VIS_PLUGIN_VALUES);
    else
      memset(module->spectrumData[channel], 0, VIS_PLUGIN_VALUES);
  }

  for (int channel = 0; channel < waveformChannels; channel++)
  {
    if (waveform)
      memcpy(module->waveformData[channel], waveform, VIS_PLUGIN_VALUES);
    else
      memset(module->waveformData[channel], 0, VIS_PLUGIN_VALUES);
  }

  module->Render(module);
}

/*
  The plugin is let go of.
*/
/*
  The plugin is told to show its own window of settings.
*/
bool VisPlugin::configure()
{
  if (!module || !module->Config)
    return false;

  module->Config(module);

  return true;
}

void VisPlugin::quit()
{
  if (module)
  {
    if (module->Quit)
      module->Quit(module);

    module = 0;
  }

  spectrumChannels = 0;
  waveformChannels = 0;

  if (handle)
  {
    dlclose(handle);
    handle = 0;
  }
}
