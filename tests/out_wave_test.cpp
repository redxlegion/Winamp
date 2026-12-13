/*
  Checks the plugin of the sound that goes into a file.

  The plugin of the output of the client of windows writes the sound of
  the player into a file of the system.  The test opens the plugin, gives
  it some sound and looks at the file that comes out of it.
*/

#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#include "../Src/Plugins/winamp/out.h"

/* the entry point of the plugin of the sound */
typedef Out_Module *(*GetOutModule)();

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
  const char *plugin = (argc > 1 ? argv[1] : "plugins/out_wave.dylib");
  const char *path = (argc > 2 ? argv[2] : "/tmp/winamp-out-wave-test.wav");

  /* the place of the file of the sound is told to the plugin */
  setenv("WINAMP_WAVE_FILE", path, 1);
  unlink(path);

  // the test loads the plugin of the directory that it is given
  void *handle = dlopen(plugin, RTLD_NOW | RTLD_LOCAL); // NOLINT(clang-analyzer-optin.taint.GenericTaint)
  if (!handle)
  {
    printf("FAIL: the plugin of the sound cannot be opened: %s\n", dlerror());
    return 1;
  }

  GetOutModule getOut = (GetOutModule)dlsym(handle, "winampGetOutModule");
  if (!getOut)
  {
    printf("FAIL: the plugin of the sound has no entry point\n");
    dlclose(handle);
    return 1;
  }

  Out_Module *output = getOut();
  if (!output)
  {
    printf("FAIL: the plugin of the sound has nothing in it\n");
    dlclose(handle);
    return 1;
  }

  output->Init();

  /* the sound of the player is 44100 hertz, two channels, sixteen bits */
  Check(output->Open(44100, 2, 16, 200, 100) == 1, "the plugin opens the file of the sound");

  /* some sound is given to the plugin */
  short samples[512];
  for (int i = 0; i < 512; i++)
    samples[i] = (short)(i * 37 - 4096);

  Check(output->Write((char *)samples, (int)sizeof(samples)) == 0,
        "the plugin takes the sound of the player");

  Check(output->GetWrittenTime() > 0, "the plugin knows how much sound it has written");
  Check(output->CanWrite() > 0, "the plugin has room for more sound");

  output->Close();
  output->Quit();

  dlclose(handle);

  /* the file of the sound is a wave file with the sound of the player */
  FILE *file = fopen(path, "rb");
  Check(file != nullptr, "the file of the sound is there");

  if (file)
  {
    unsigned char header[44];
    size_t got = fread(header, 1, sizeof(header), file);

    Check(got == sizeof(header), "the header of the file of the sound is there");
    Check(memcmp(header, "RIFF", 4) == 0, "the file of the sound is a wave file");
    Check(memcmp(header + 8, "WAVE", 4) == 0, "the file of the sound is a wave file");
    Check(memcmp(header + 12, "fmt ", 4) == 0, "the file of the sound has the shape of it");
    Check(memcmp(header + 36, "data", 4) == 0, "the file of the sound has the sound of it");

    /* the sound of the player is two channels of sixteen bits */
    Check(header[20] == 1 && header[22] == 2 && header[34] == 16,
          "the sound of the file is the sound of the player");

    /* the rate of the sound is 44100 */
    unsigned int rate = header[24] | (header[25] << 8) | (header[26] << 16) | (header[27] << 24);
    Check(rate == 44100, "the rate of the sound of the file is the rate of the player");

    /* the size of the sound is the size of it */
    unsigned int size = header[40] | (header[41] << 8) | (header[42] << 16) | (header[43] << 24);
    Check(size == sizeof(samples), "the size of the sound of the file is the size of it");

    /* the sound of the player is in the file */
    short inFile[512];
    got = fread(inFile, 1, sizeof(inFile), file);
    Check(got == sizeof(inFile) && memcmp(inFile, samples, sizeof(samples)) == 0,
          "the sound of the player is in the file");

    fclose(file);
  }

  unlink(path);

  printf("%s\n", g_failures ? "FAIL" : "OK");
  return g_failures ? 1 : 0;
}
