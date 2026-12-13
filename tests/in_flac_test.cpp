/*
  Checks the plugin of the input that reads the songs of the flac.

  The plugin of the input of the client of windows reads the songs of
  the flac with the library of the flac.  The test opens the plugin,
  asks it whether it reads the song and plays it.
*/

#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include "../Src/Plugins/winamp/in.h"

/* the entry point of the plugin of the input */
typedef In_Module *(*GetInModule)();

static int g_failures = 0;


/*
  The song is opened in the thread of the sound, so that the player is
  not held up by the opening of it.  The test waits for the song to be
  there.
*/
static bool WaitForTheSong(In_Module *input)
{
  for (int i = 0; i < 300; i++)
  {
    if (input->GetLength() > 0)
      return true;
    usleep(10000);
  }
  return false;
}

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

static wchar_t *Wide(const char *text)
{
  size_t length = strlen(text) + 1;
  wchar_t *wide = (wchar_t *)malloc(length * sizeof(wchar_t));
  size_t at = 0;
  while (text[at] && at < length - 1)
  {
    wide[at] = (wchar_t)(unsigned char)text[at];
    at++;
  }
  wide[at] = 0;
  return wide;
}

/* the plugin tells the rate and the rate of the sound of the file */
typedef int (*GetNumber)();

int main(int argc, char **argv)
{
  const char *plugin = (argc > 1 ? argv[1] : "plugins/in_flac.dylib");
  const char *song = (argc > 2 ? argv[2] : "flac-test.flac");

  // the test loads the plugin of the directory that it is given
  void *handle = dlopen(plugin, RTLD_NOW | RTLD_LOCAL); // NOLINT(clang-analyzer-optin.taint.GenericTaint)
  if (!handle)
  {
    printf("FAIL: the plugin of the input cannot be opened\n");
    return 1;
  }

  GetInModule getIn = (GetInModule)dlsym(handle, "winampGetInModule2");
  if (!getIn)
  {
    printf("FAIL: the plugin of the input has no entry point\n");
    return 1;
  }

  In_Module *input = getIn();
  if (!input)
  {
    printf("FAIL: the plugin of the input is not there\n");
    return 1;
  }

  wchar_t *path = Wide(song);

  /* the plugin knows the songs of the flac */
  Check(input->IsOurFile(path) == 1, "the plugin reads the songs of the flac");

  /* a file that is not a song is not read */
  const char *notASong = "/tmp/winamp-flac-test-not-a-song.txt";
  FILE *file = fopen(notASong, "wb");
  if (file)
  {
    fwrite("this is not a song", 1, 18, file);
    fclose(file);

    wchar_t *txt = Wide(notASong);
    Check(input->IsOurFile(txt) == 0, "the plugin does not read the files that are not songs");
  }
  else
  {
    Check(false, "the file that is not a song can be made");
  }

  /* the name of the song and the time of it come out of the file */
  wchar_t title[GETFILEINFO_TITLE_LENGTH];
  int length = -1;
  input->GetFileInfo(path, title, &length);

  Check(title[0] != 0, "the song of the flac has a name");

  /*
    The name of the song is the one who made it and the name of it, the
    same way the client of windows writes it.
  */
  Check(wcscmp(title, L"Test Artist - Flac Test Song") == 0,
        "the name of the song comes from the comments of the file");

  Check(length > 2900 && length < 3100, "the time of the song is three seconds");

  input->Init();

  /* the song is played, and the length of it is known */
  Check(input->Play(path) == 0, "the song of the flac is played");

  /* the song is opened in the thread of the sound, so the test waits for it */
  Check(WaitForTheSong(input), "the song of the flac is opened");

  int playedLength = input->GetLength();
  Check(playedLength > 2900 && playedLength < 3100, "the length of the song is three seconds");

  /* the plugin tells the rate of the sound and the rate of the sound of the file */
  GetNumber getBitrate = (GetNumber)dlsym(handle, "winampGetBitrate");
  GetNumber getSampleRate = (GetNumber)dlsym(handle, "winampGetSampleRate");

  Check(getBitrate && getBitrate() > 0, "the rate of the sound of the song is known");
  Check(getSampleRate && getSampleRate() == 44100, "the rate of the sound of the song is 44100");

  /* the song can be paused and unpaused */
  input->Pause();
  Check(input->IsPaused() == 1, "the song is paused");
  input->UnPause();
  Check(input->IsPaused() == 0, "the song is not paused any more");

  /* the song stops */
  input->Stop();
  input->Quit();

  unlink(notASong);

  free(path);

  printf("%s\n", g_failures ? "FAIL" : "OK");
  return g_failures ? 1 : 0;
}
