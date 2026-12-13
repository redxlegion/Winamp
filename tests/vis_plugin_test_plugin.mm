/*
  A plugin of the visualiser for the tests.

  It is a plugin of the visualiser of the client of windows: it has the
  interface of it and it draws the sound of the song in a window of its
  own.  The tests use it to see that the player takes a plugin of the
  visualiser up and gives the sound of the song to it.

  The plugin writes the sound that it gets into a file, so that the test
  can see that the player gave it the sound.
*/

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <bfc/platform/platform.h>

#include "../../Src/Winamp/VIS.H"

/* the file the sound is written into */
static const char *g_output = NULL;

/* the number of the times the plugin has drawn the sound */
static int g_renders = 0;

/* the sound of the last moment */
static unsigned char g_spectrum[576];
static unsigned char g_waveform[576];

void winampVisSetOutput(const char *path)
{
  g_output = path;
}

int winampVisGetRenders()
{
  return g_renders;
}

const unsigned char *winampVisGetSpectrum()
{
  return g_spectrum;
}

static int visInit(winampVisModule *module)
{
  module->spectrumNch = 1;
  module->waveformNch = 1;
  module->latencyMs = 0;
  module->delayMs = 0;

  if (!g_output)
    g_output = getenv("WINAMP_VIS_TEST_OUTPUT");

  return 0;
}

static int visRender(winampVisModule *module)
{
  if (g_output)
  {
    FILE *file = fopen(g_output, "wb");
    if (file)
    {
      fwrite(module->spectrumData[0], 1, 576, file);
      fwrite(module->waveformData[0], 1, 576, file);
      fclose(file);
    }
  }

  g_renders++;

  return 0;
}

static void visQuit(winampVisModule *module)
{
}

static winampVisModule g_module;

static winampVisModule *visGetModule(int index)
{
  if (index != 0)
    return NULL;

  g_module.description = (char *)"the plugin of the test";
  g_module.hwndParent = NULL;
  g_module.hDllInstance = NULL;
  g_module.sRate = 44100;
  g_module.nCh = 2;
  g_module.latencyMs = 0;
  g_module.delayMs = 0;
  g_module.spectrumNch = 1;
  g_module.waveformNch = 1;
  g_module.Init = visInit;
  g_module.Render = visRender;
  g_module.Quit = visQuit;
  g_module.userData = NULL;

  return &g_module;
}

static winampVisHeader g_header;

extern "C" __attribute__((visibility("default")))
winampVisHeader *winampVisGetHeader(HWND parent)
{
  (void)parent;

  g_header.version = VIS_HDRVER;
  g_header.description = (char *)"the plugin of the test";
  g_header.getModule = visGetModule;

  return &g_header;
}
