/*
  Runtime test for the plugin loader.

  It loads the built plugins the way the player does - with dlopen() by
  path - and calls their entry points, so that the plugin ABI is checked
  against the plugins that are built for macOS.
*/

#include <dlfcn.h>
#include <stdio.h>
#include <string.h>

#include <bfc/platform/platform.h>

/* the Winamp output plugin interface, see Src/Plugins/winamp/out.h */
typedef struct
{
  int version;
  char *description;
  int inOrdinal;
  HWND hmainwindow;
  HINSTANCE hdllInstance;
  void (*Config)(HWND hwnd);
  void (*About)(HWND hwnd);
  void (*Init)();
  void (*Quit)();
  int (*Open)(int samplerate, int numchannels, int bitspersamp, int bufferlenms, int prebufferms);
  void (*Close)();
  int (*Write)(char *buf, int len);
  int (*CanWrite)();
  int (*IsPlaying)();
  int (*Pause)(int pause);
  void (*SetVolume)(int volume);
  void (*SetPan)(int pan);
  void (*Flush)(int t);
  int (*GetOutputTime)();
  int (*GetWrittenTime)();
} Out_Module;

static int failures = 0;

static void *load(const char *dir, const char *name)
{
  char path[1024];
  snprintf(path, sizeof(path), "%s/%s.dylib", dir, name);
  // the test loads the plugin of the directory that it is given
  void *handle = dlopen(path, RTLD_NOW | RTLD_LOCAL); // NOLINT(clang-analyzer-optin.taint.GenericTaint)
  if (!handle)
  {
    printf("FAIL: cannot load %s: %s\n", path, dlerror());
    failures++;
  }
  return handle;
}

int main(int argc, char **argv)
{
  const char *dir = (argc > 1 ? argv[1] : ".");

  /* the output plugin exports the module structure */
  {
    void *handle = load(dir, "out_null");
    if (handle)
    {
      typedef Out_Module *(*GetOutModule)();
      GetOutModule getOutModule = (GetOutModule)dlsym(handle, "winampGetOutModule");
      if (!getOutModule)
      {
        printf("FAIL: out_null does not export winampGetOutModule\n");
        failures++;
      }
      else
      {
        Out_Module *mod = getOutModule();
        if (!mod || !mod->description || !mod->Open || !mod->Write)
        {
          printf("FAIL: out_null returned an incomplete module\n");
          failures++;
        }
        else
        {
          printf("out_null: version=0x%X description=\"%s\"\n", mod->version, mod->description);
          if (mod->version != 0x19)
          {
            printf("FAIL: out_null has a version that is not the one of the client\n");
            failures++;
          }
        }
      }
      dlclose(handle);
    }
  }

  /* the components export the component interface */
  {
    const char *components[] = { "plLoadEx", "coverdirectory" };
    for (size_t i = 0; i < sizeof(components) / sizeof(components[0]); i++)
    {
      void *handle = load(dir, components[i]);
      if (!handle)
        continue;
      typedef void *(*GetComponent)();
      GetComponent getComponent = (GetComponent)dlsym(handle, "GetWinamp5SystemComponent");
      if (!getComponent)
      {
        printf("FAIL: %s does not export GetWinamp5SystemComponent\n", components[i]);
        failures++;
      }
      else if (!getComponent())
      {
        printf("FAIL: %s returned no component\n", components[i]);
        failures++;
      }
      else
      {
        printf("%s: component ok\n", components[i]);
      }
      dlclose(handle);
    }
  }

  printf("%s\n", failures ? "FAIL" : "OK");
  return failures ? 1 : 0;
}
