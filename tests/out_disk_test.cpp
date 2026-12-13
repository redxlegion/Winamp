/*
  Checks the plugin of the sound that goes on the disk.

  The plugin of the output of the client of windows writes the sound of
  the player on the disk of the system.  The test opens the plugin, gives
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
  const char *plugin = (argc > 1 ? argv[1] : "plugins/out_disk.dylib");
  const char *path = (argc > 2 ? argv[2] : "/tmp/winamp-out-disk-test.pcm");

  /* the place of the file of the sound is told to the plugin */
  setenv("WINAMP_DISK_FILE", path, 1);
  unlink(path);

  // the test loads the plugin of the directory that it is given
  void *handle = dlopen(plugin, RTLD_NOW | RTLD_LOCAL); // NOLINT(clang-analyzer-optin.taint.GenericTaint)
  if (!handle)
  {
    printf("FAIL: the plugin of the sound cannot be opened\n");
    return 1;
  }

  GetOutModule getOut = (GetOutModule)dlsym(handle, "winampGetOutModule");
  if (!getOut)
  {
    printf("FAIL: the plugin of the sound has no entry point\n");
    return 1;
  }

  Out_Module *output = getOut();
  if (!output)
  {
    printf("FAIL: the plugin of the sound is not there\n");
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

  /* the file of the sound has the sound of the player in it, without a header */
  FILE *file = fopen(path, "rb");
  Check(file != nullptr, "the file of the sound is there");

  if (file)
  {
    unsigned char buffer[1024];
    size_t read = fread(buffer, 1, sizeof(buffer), file);
    fclose(file);

    Check(read == sizeof(samples), "the file of the sound has the sound of the player in it");

    bool same = (read == sizeof(samples)) && (memcmp(buffer, samples, read) == 0);
    Check(same, "the sound of the file is the sound of the player");
  }

  unlink(path);

  printf("%s\n", g_failures ? "FAIL" : "OK");
  return g_failures ? 1 : 0;
}
