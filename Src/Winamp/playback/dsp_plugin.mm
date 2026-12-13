/*
  The plugins of the sound effects of the player.

  The libraries of them are opened
*/

#include "dsp_plugin.h"

#include <dlfcn.h>
#include <stdio.h>
#include <string.h>

#include <dirent.h>

DspPlugin::DspPlugin() : handle(nullptr), module(nullptr)
{
}

DspPlugin::~DspPlugin()
{
  close();
}

/*
  The libraries of the effects that are in the directory of the plugins.
  The names of them are the ones of the client of windows: they begin
  with "DSP_" and they end with ".dylib".
*/
std::vector<std::string> DspPlugin::list(const std::string &directory)
{
  std::vector<std::string> names;

  DIR *place = opendir(directory.c_str());
  if (!place)
    return names;

  struct dirent *entry;
  while ((entry = readdir(place)) != nullptr)
  {
    std::string name = entry->d_name;

    if (name.size() < 10)
      continue;

    if (name.compare(0, 4, "DSP_") != 0)
      continue;

    if (name.compare(name.size() - 6, 6, ".dylib") != 0)
      continue;

    names.push_back(name);
  }

  closedir(place);

  /* the names are in the same order every time */
  for (size_t i = 0; i < names.size(); i++)
  {
    for (size_t j = i + 1; j < names.size(); j++)
    {
      if (names[j] < names[i])
      {
        std::string swap = names[i];
        names[i] = names[j];
        names[j] = swap;
      }
    }
  }

  return names;
}

/*
  The effect of the library is opened.  The library has the way to get
  to the effects of it at the beginning of it, and the effect that is
  chosen is the one that is taken.
*/
bool DspPlugin::open(const std::string &path, int number)
{
  close();

  handle = dlopen(path.c_str(), RTLD_NOW | RTLD_LOCAL);
  if (!handle)
    return false;

  typedef WinampDspHeader *(*GetHeader)(void *parent);
  GetHeader getHeader = (GetHeader)dlsym(handle, "winampDSPGetHeader2");
  if (!getHeader)
  {
    close();
    return false;
  }

  WinampDspHeader *header = getHeader(nullptr);
  if (!header || header->version < WINAMP_DSP_HEADER_VERSION ||
      header->version >= WINAMP_DSP_HEADER_VERSION + 0x10 || !header->getModule)
  {
    close();
    return false;
  }

  module = header->getModule(number);
  if (!module)
  {
    close();
    return false;
  }

  fileName = path;

  const char *description = module->description;
  name = description ? description : "";

  if (module->init)
    module->init(module);

  return true;
}

/*
  The effect of the library is let go.
*/
void DspPlugin::close()
{
  if (module)
  {
    if (module->quit)
      module->quit(module);

    module = nullptr;
  }

  if (handle)
  {
    dlclose(handle);
    handle = nullptr;
  }
}

/*
  The sound of the song is changed by the effect.
*/
int DspPlugin::modifySamples(short *samples, int count, int bps, int channels, int rate)
{
  if (!module || !module->modifySamples)
    return count;

  return module->modifySamples(module, samples, count, bps, channels, rate);
}

/*
  The window of the settings of the effect is shown.
*/
void DspPlugin::configure()
{
  if (module && module->config)
    module->config(module);
}
