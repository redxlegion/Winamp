/*
  Checks the way the plugin of the input gives the samples to the player.

  The player changes the samples of the song before they are played, and
  the plugin of the input is the one that asks for it.  The number of the
  samples that the plugin gives is the number of the samples of one
  channel, the same way the plugins of the client of windows do it, so
  the number of the samples that the player gets and the number of the
  bytes that the output plugin gets have to be the same.
*/

#include <dlfcn.h>
#include <stdio.h>
#include <string.h>
#include <wchar.h>

#include <unistd.h>

#include <atomic>

#include "../Src/Plugins/winamp/in.h"

static int g_failures = 0;

/* the number of the samples that the plugin gave to the player */
static std::atomic<int> g_samples(0);

/* the number of the bytes that the output plugin got */
static std::atomic<int> g_bytes(0);

/* the player says that it changes the samples of the song */
static int dspIsActive()
{
  return 1;
}

static int dspDoSamples(short *samples, int numsamples, int bps, int nch, int srate)
{
  g_samples.store(numsamples);
  return numsamples;
}

/* the output plugin of the test: it throws the samples away */
static int outWrite(char *buf, int len)
{
  g_bytes.store(len);
  return 0;
}

static int outCanWrite()
{
  return 1024 * 1024;
}

static void outFlush(int t)
{
}

static int outGetOutputTime()
{
  return 0;
}

static int outGetWrittenTime()
{
  return 0;
}

static int outIsPlaying()
{
  return 1;
}

static int outPause(int pause)
{
  return pause;
}

static void outSetVolume(int volume)
{
}

static void outSetPan(int pan)
{
}

static void outConfig(HWND hwnd)
{
}

static void outAbout(HWND hwnd)
{
}

static void outInit()
{
}

static void outQuit()
{
}

static int outOpen(int rate, int channels, int bits, int bufferMs, int prebufferMs)
{
  return 0;
}

static void outClose()
{
}

/*
  Writes a wave file with a tone in it, so that there is a song to play.
*/
static bool WriteWave(const char *path, int milliseconds, int rate)
{
  FILE *file = fopen(path, "wb");
  if (!file)
    return false;

  int samples = rate * milliseconds / 1000;
  int dataBytes = samples * 2 * 2;

  unsigned char header[44];
  memcpy(header, "RIFF", 4);
  header[4] = (unsigned char)((dataBytes + 36) & 0xFF);
  header[5] = (unsigned char)(((dataBytes + 36) >> 8) & 0xFF);
  header[6] = (unsigned char)(((dataBytes + 36) >> 16) & 0xFF);
  header[7] = (unsigned char)(((dataBytes + 36) >> 24) & 0xFF);
  memcpy(header + 8, "WAVEfmt ", 8);
  header[16] = 16;
  header[17] = 0;
  header[18] = 0;
  header[19] = 0;
  header[20] = 1;
  header[21] = 0;
  header[22] = 2;
  header[23] = 0;
  header[24] = (unsigned char)(rate & 0xFF);
  header[25] = (unsigned char)((rate >> 8) & 0xFF);
  header[26] = (unsigned char)((rate >> 16) & 0xFF);
  header[27] = (unsigned char)((rate >> 24) & 0xFF);
  header[28] = (unsigned char)((rate * 4) & 0xFF);
  header[29] = (unsigned char)(((rate * 4) >> 8) & 0xFF);
  header[30] = (unsigned char)(((rate * 4) >> 16) & 0xFF);
  header[31] = (unsigned char)(((rate * 4) >> 24) & 0xFF);
  header[32] = 4;
  header[33] = 0;
  header[34] = 16;
  header[35] = 0;
  memcpy(header + 36, "data", 4);
  header[40] = (unsigned char)(dataBytes & 0xFF);
  header[41] = (unsigned char)((dataBytes >> 8) & 0xFF);
  header[42] = (unsigned char)((dataBytes >> 16) & 0xFF);
  header[43] = (unsigned char)((dataBytes >> 24) & 0xFF);

  fwrite(header, 1, sizeof(header), file);

  for (int i = 0; i < samples; i++)
  {
    double phase = 2.0 * 3.14159265358979 * 440.0 * i / rate;
    short sample = (short)(sin(phase) * 10000.0);

    for (int channel = 0; channel < 2; channel++)
    {
      unsigned char bytes[2];
      bytes[0] = (unsigned char)(sample & 0xFF);
      bytes[1] = (unsigned char)((sample >> 8) & 0xFF);
      fwrite(bytes, 1, 2, file);
    }
  }

  fclose(file);
  return true;
}

int main(int argc, char **argv)
{
  const char *dir = (argc > 1 ? argv[1] : ".");
  const char *song = (argc > 2 ? argv[2] : "/tmp/winamp-plugin-dsp-test.wav");

  if (!WriteWave(song, 2000, 44100))
  {
    printf("FAIL: cannot make the song of the test\n");
    return 1;
  }

  /* the plugin of the input of macOS */
  char path[1024];
  snprintf(path, sizeof(path), "%s/in_mac.dylib", dir);
  // the test loads the plugin of the directory that it is given
  void *handle = dlopen(path, RTLD_NOW | RTLD_LOCAL); // NOLINT(clang-analyzer-optin.taint.GenericTaint)
  if (!handle)
  {
    printf("FAIL: cannot load the plugin of the input: %s\n", dlerror());
    return 1;
  }

  typedef In_Module *(*GetInModule)();
  GetInModule getInModule = (GetInModule)dlsym(handle, "winampGetInModule2");
  if (!getInModule)
  {
    printf("FAIL: the plugin of the input does not export winampGetInModule2\n");
    return 1;
  }

  In_Module *mod = getInModule();
  if (!mod)
  {
    printf("FAIL: the plugin of the input returned no module\n");
    return 1;
  }

  /* the output plugin of the test */
  Out_Module out;
  memset(&out, 0, sizeof(out));
  out.Write = outWrite;
  out.CanWrite = outCanWrite;
  out.Flush = outFlush;
  out.GetOutputTime = outGetOutputTime;
  out.GetWrittenTime = outGetWrittenTime;
  out.IsPlaying = outIsPlaying;
  out.Pause = outPause;
  out.SetVolume = outSetVolume;
  out.SetPan = outSetPan;
  out.Config = outConfig;
  out.About = outAbout;
  out.Init = outInit;
  out.Quit = outQuit;
  out.Open = outOpen;
  out.Close = outClose;
  mod->outMod = &out;

  /* the entry points of the sound of the player */
  mod->dsp_isactive = dspIsActive;
  mod->dsp_dosamples = dspDoSamples;

  /* the song plays */
  wchar_t wideSong[1024];
  size_t at = 0;
  for (; song[at] && at < sizeof(wideSong) - 1; at++)
    wideSong[at] = (wchar_t)(unsigned char)song[at];
  wideSong[at] = 0;

  if (mod->Play(wideSong) != 0)
  {
    printf("FAIL: the plugin of the input does not play the song\n");
    return 1;
  }

  /* the samples come to the player */
  for (int i = 0; i < 100 && g_bytes.load() == 0; i++)
    usleep(20000);

  mod->Stop();

  int samples = g_samples.load();
  int bytes = g_bytes.load();

  if (!bytes)
  {
    printf("FAIL: the plugin of the input gave no samples to the player\n");
    g_failures++;
  }
  else if (samples * 2 * 2 != bytes)
  {
    printf("FAIL: the plugin gave %d samples to the player and the output got %d bytes\n",
           samples, bytes);
    g_failures++;
  }
  else
  {
    printf("ok: the plugin gives the samples of one channel to the player\n");
  }

  printf("%s\n", g_failures ? "FAIL" : "OK");
  return g_failures ? 1 : 0;
}
