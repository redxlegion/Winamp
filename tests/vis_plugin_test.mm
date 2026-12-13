/*
  Checks that the player takes a plugin of the visualiser up and gives
  the sound of the song to it.

  The test uses a plugin of the visualiser of its own: the plugin writes
  the sound that it gets into a file, and the test looks at the file.
*/

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <string>
#include <wchar.h>

#include <sys/stat.h>
#include <unistd.h>

#include <bfc/platform/platform.h>

#include "../Src/Winamp/playback/vis_plugin.h"
#include "../Src/Winamp/playback/playback.h"

static int g_failures = 0;

static void Check(bool ok, const char *what)
{
  if (ok)
  {
    printf("ok: %s\n", what);
  }
  else
  {
    printf("FAIL: %s\n", what);
    g_failures++;
  }
}

/* the name of the file of the plugin of the test */
static const char *PluginName = "vis_plugin_test_plugin.dylib";

/*
  The plugin of the test is put in the directory of the plugins of the
  visualiser, the same way the player looks for it.
*/
static bool PutPluginInPlace(const char *directory, const char *plugin)
{
  /* the directory of the plugins of the player */
  mkdir(directory, 0755);

  std::string visDirectory(directory);
  visDirectory += "/vis";

  if (mkdir(visDirectory.c_str(), 0755) != 0)
  {
    /* the directory is perhaps already there */
    struct stat info;
    if (stat(visDirectory.c_str(), &info) != 0)
      return false;
  }

  std::string path(visDirectory);
  path += '/';
  path += PluginName;

  unlink(path.c_str());

  if (symlink(plugin, path.c_str()) != 0)
    return false;

  return true;
}

int main(int argc, char **argv)
{
  const char *plugin = (argc > 1 ? argv[1] : ".");
  const char *directory = (argc > 2 ? argv[2] : "/tmp/winamp-vis-plugin-test");
  const char *output = (argc > 3 ? argv[3] : "/tmp/winamp-vis-plugin-test.bin");

  setvbuf(stdout, NULL, _IONBF, 0);

  if (!PutPluginInPlace(directory, plugin))
  {
    printf("FAIL: cannot put the plugin of the test in place\n");
    return 1;
  }

  setenv("WINAMP_VIS_TEST_OUTPUT", output, 1);
  unlink(output);

  /*
    The plugin of the visualiser is taken up out of the directory of the
    plugins of the player.
  */
  VisPlugin vis;
  Check(!vis.isLoaded(), "the plugin of the visualiser is not there at the start");

  std::wstring widePlugin;
  for (size_t i = 0; plugin[i]; i++)
    widePlugin += (wchar_t)(unsigned char)plugin[i];

  Check(vis.load(widePlugin.c_str()), "the plugin of the visualiser is taken up");
  Check(vis.isLoaded(), "the plugin of the visualiser is there");

  Check(vis.init(NULL, 44100, 2), "the plugin of the visualiser comes up");

  /*
    The sound of the song is given to the plugin, and the plugin draws
    it.
  */
  unsigned char spectrum[VIS_PLUGIN_VALUES];
  unsigned char waveform[VIS_PLUGIN_VALUES];

  for (int i = 0; i < VIS_PLUGIN_VALUES; i++)
  {
    spectrum[i] = (unsigned char)(i & 0xFF);
    waveform[i] = (unsigned char)(255 - (i & 0xFF));
  }

  vis.render(spectrum, waveform);

  /* the plugin has written the sound that it got into the file */
  FILE *file = fopen(output, "rb");
  Check(file != NULL, "the plugin of the visualiser has drawn the sound");

  if (file)
  {
    unsigned char gotSpectrum[VIS_PLUGIN_VALUES];
    unsigned char gotWaveform[VIS_PLUGIN_VALUES];

    size_t readSpectrum = fread(gotSpectrum, 1, VIS_PLUGIN_VALUES, file);
    size_t readWaveform = fread(gotWaveform, 1, VIS_PLUGIN_VALUES, file);
    fclose(file);

    Check(readSpectrum == VIS_PLUGIN_VALUES && readWaveform == VIS_PLUGIN_VALUES,
          "the plugin of the visualiser got the whole of the sound");

    Check(memcmp(gotSpectrum, spectrum, VIS_PLUGIN_VALUES) == 0,
          "the plugin of the visualiser got the bands of the sound");

    Check(memcmp(gotWaveform, waveform, VIS_PLUGIN_VALUES) == 0,
          "the plugin of the visualiser got the shape of the sound");
  }

  vis.quit();
  Check(!vis.isLoaded(), "the plugin of the visualiser is let go of");

  /*
    The player finds the plugins of the visualiser in the directory of
    the plugins of the player.
  */
  Playback playback;

  wchar_t wideDirectory[1024];
  size_t at = 0;
  for (; directory[at] && at < 1023; at++) wideDirectory[at] = (wchar_t)(unsigned char)directory[at];
  wideDirectory[at] = 0;

  playback.setPluginDirectory(wideDirectory);

  std::vector<std::wstring> plugins = playback.listVisPlugins();
  Check(plugins.size() == 1, "the player finds the plugin of the visualiser");
  Check(plugins.size() == 1 && plugins[0] == L"vis_plugin_test_plugin",
        "the plugin of the visualiser is found by its name");

  /* the plugin of the visualiser is taken up by the player */
  playback.setVisPlugin(!plugins.empty() ? plugins[0].c_str() : L"");
  Check(playback.startVisPlugin(NULL), "the player takes the plugin of the visualiser up");

  playback.renderVisPlugin();

  file = fopen(output, "rb");
  Check(file != NULL, "the player gives the sound to the plugin of the visualiser");
  if (file)
    fclose(file);

  playback.stopVisPlugin();

  printf("%s\n", g_failures ? "FAIL" : "OK");
  return g_failures ? 1 : 0;
}
