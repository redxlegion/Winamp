/*
  Checks the plugins of the player.

  The plugins of the client of windows are in a folder of their own, and
  the player lets the ones that read the songs and write the sound be
  chosen.  The test looks for the plugins in the folder of them and opens
  the ones that the player uses.
*/

#include <stdio.h>
#include <string.h>
#include <wchar.h>

#include <string>
#include <vector>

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

int main(int argc, char **argv)
{
  const char *directory = (argc > 1 ? argv[1] : "plugins");

  wchar_t wide[1024];
  size_t at = 0;
  for (; directory[at] && at < sizeof(wide) / sizeof(*wide) - 1; at++)
    wide[at] = (wchar_t)(unsigned char)directory[at];
  wide[at] = 0;

  /* the plugins of the player are in the folder of them */
  std::vector<std::wstring> names;
  PluginNames(wide, names);

  Check(!names.empty(), "the plugins of the player are found");

  bool hasInput = false;
  bool hasOutput = false;

  for (size_t i = 0; i < names.size(); i++)
  {
    std::string narrow;
    for (size_t letter = 0; letter < names[i].size(); letter++)
      narrow += (char)(names[i][letter] & 0xFF);

    if (narrow == "in_mac")
      hasInput = true;
    if (narrow == "out_coreaudio")
      hasOutput = true;

    /* the names of the plugins do not have the end of the files in them */
    if (narrow.size() > 6 && narrow.compare(narrow.size() - 6, 6, ".dylib") == 0)
    {
      printf("FAIL: the name of the plugin has the end of the file in it: %s\n", narrow.c_str());
      g_failures++;
    }
  }

  Check(hasInput, "the plugin that reads the songs is there");
  Check(hasOutput, "the plugin that writes the sound is there");

  /* the folder of the plugins that is not there has no plugins in it */
  {
    std::vector<std::wstring> none;
    PluginNames(L"/tmp/winamp-no-plugins-here", none);
    Check(none.empty(), "the folder that is not there has no plugins in it");
  }

  printf("%s\n", g_failures ? "FAIL" : "OK");
  return g_failures ? 1 : 0;
}
