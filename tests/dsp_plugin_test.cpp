/*
  Checks the plugins of the sound effects of the player.

  The libraries of the effects are the ones of the client of windows:
  they are in the folder of the plugins, their names begin with "DSP_"
  and they end with the name of the library of the system.
*/

#include <stdio.h>
#include <string.h>

#include <sys/stat.h>
#include <unistd.h>

#include "../Src/Winamp/playback/dsp_plugin.h"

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

int main()
{
  const char *directory = "/tmp/winamp-dsp-plugin-test";
  mkdir(directory, 0755);

  /* the libraries of the effects and the other files of the folder */
  const char *names[] = {"/tmp/winamp-dsp-plugin-test/DSP_one.dylib",
                         "/tmp/winamp-dsp-plugin-test/DSP_two.dylib",
                         "/tmp/winamp-dsp-plugin-test/other.dylib",
                         "/tmp/winamp-dsp-plugin-test/DSP_three.txt",
                         "/tmp/winamp-dsp-plugin-test/DSP_four"};

  for (size_t i = 0; i < sizeof(names) / sizeof(*names); i++)
  {
    FILE *handle = fopen(names[i], "wb");
    if (handle)
      fclose(handle);
  }

  std::vector<std::string> found = DspPlugin::list(directory);

  Check(found.size() == 2, "the libraries of the effects are the ones of the client of windows");

  bool one = false;
  bool two = false;

  for (size_t i = 0; i < found.size(); i++)
  {
    if (found[i] == "DSP_one.dylib")
      one = true;
    if (found[i] == "DSP_two.dylib")
      two = true;
  }

  Check(one, "the first library of the effects is there");
  Check(two, "the second library of the effects is there");

  /* a library that is not there is not opened */
  {
    DspPlugin plugin;
    Check(!plugin.open("/tmp/winamp-dsp-plugin-test/DSP_three.dylib", 0),
          "the library of the effects that is not there is not opened");
    Check(!plugin.isOpen(), "the effect is not open");
  }

  /* the library of the effects is let go */
  {
    DspPlugin plugin;
    plugin.open("/tmp/winamp-dsp-plugin-test/DSP_one.dylib", 0);
    plugin.close();
    Check(!plugin.isOpen(), "the effect is let go");
  }

  for (size_t i = 0; i < sizeof(names) / sizeof(*names); i++)
    remove(names[i]);
  rmdir(directory);

  if (g_failures)
  {
    printf("FAIL\n");
    return 1;
  }

  printf("OK\n");
  return 0;
}
