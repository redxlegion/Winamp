/*
  The plugin of the sound that goes into a file.

  The sound of the player is written into a file of the system as a wave
  file.
*/

#include <bfc/platform/platform.h>
#include <bfc/wasabi_std.h>
#include <bfc/string/utf8.h>

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <string>

/*
  The wide form of the bytes of UTF-8.  The names of the files of macOS
  are in UTF-8, and the plugin keeps them in the wide form.
*/
static std::wstring wideFromUtf8(const char *bytes, size_t length)
{
  std::wstring out;

  if (!bytes || !length)
    return out;

  std::string text(bytes, length);
  wchar_t *wide = UTF8_to_WCHAR(text.c_str());
  if (!wide)
    return out;

  out = wide;
  free(wide);

  return out;
}



#include "../../winamp/out.h"

#import <AppKit/AppKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

#define PI_VER "v1.0"

/*
  The file the sound goes into, and the things that are known about the
  sound of it.
*/
static FILE *g_file = nullptr;
static int g_samplerate = 44100;
static int g_channels = 2;
static int g_bits = 16;
static int g_written = 0;
static int g_paused = 0;

/*
  The name of the file the sound goes into.  It is kept between the runs
  of the player.
*/
static wchar_t g_path[1024];

/*
  The file of the settings of the plugin.  It is in the place where the
  settings of the player are, and it holds the name of the file the sound
  goes into.
*/
static NSString *SettingsPath()
{
  NSArray *directories = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory,
                                                             NSUserDomainMask, YES);
  NSString *base = [directories firstObject];
  if (!base)
    return nil;

  return [[base stringByAppendingPathComponent:@"Winamp"]
             stringByAppendingPathComponent:@"out_wave.conf"];
}

/*
  The name of the file the sound goes into is read out of the file of the
  settings of the plugin.
*/
static void ReadSetting()
{
  NSString *path = SettingsPath();
  if (!path)
    return;

  NSString *text = [NSString stringWithContentsOfFile:path
                                             encoding:NSUTF8StringEncoding
                                                error:nil];
  if (!text)
    return;

  std::wstring wide = wideFromUtf8([text UTF8String], strlen([text UTF8String]));
  size_t at = 0;
  for (; wide[at] && at < sizeof(g_path) / sizeof(*g_path) - 1; at++)
    g_path[at] = wide[at];
  g_path[at] = 0;
}

/*
  The name of the file the sound goes into is written into the file of
  the settings of the plugin, so that it is there the next time the
  player is started.
*/
static void WriteSetting()
{
  NSString *path = SettingsPath();
  if (!path)
    return;

  std::string narrow;
  for (size_t at = 0; g_path[at] && at < sizeof(g_path) / sizeof(*g_path) - 1; at++)
    narrow += (char)(g_path[at] & 0xFF);

  NSString *text = [NSString stringWithUTF8String:narrow.c_str()];
  if (!text)
    return;

  /* the place of the settings is made when it is not there */
  [[NSFileManager defaultManager]
      createDirectoryAtPath:[path stringByDeletingLastPathComponent]
withIntermediateDirectories:YES
                 attributes:nil
                      error:nil];

  [text writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

/*
  The header of the wave file is written when the file is closed, for the
  size of the sound of it is not known before that.
*/
static void WriteHeader(FILE *file, int dataBytes)
{
  unsigned char header[44];

  int blockAlign = g_channels * g_bits / 8;
  int byteRate = g_samplerate * blockAlign;

  memcpy(header, "RIFF", 4);
  header[4] = (unsigned char)(dataBytes + 36);
  header[5] = (unsigned char)((dataBytes + 36) >> 8);
  header[6] = (unsigned char)((dataBytes + 36) >> 16);
  header[7] = (unsigned char)((dataBytes + 36) >> 24);

  memcpy(header + 8, "WAVE", 4);
  memcpy(header + 12, "fmt ", 4);

  header[16] = 16;
  header[17] = 0;
  header[18] = 0;
  header[19] = 0;

  header[20] = 1; /* the sound is in the way of the waves */
  header[21] = 0;

  header[22] = (unsigned char)g_channels;
  header[23] = 0;

  header[24] = (unsigned char)(g_samplerate & 0xFF);
  header[25] = (unsigned char)((g_samplerate >> 8) & 0xFF);
  header[26] = (unsigned char)((g_samplerate >> 16) & 0xFF);
  header[27] = (unsigned char)((g_samplerate >> 24) & 0xFF);

  header[28] = (unsigned char)(byteRate & 0xFF);
  header[29] = (unsigned char)((byteRate >> 8) & 0xFF);
  header[30] = (unsigned char)((byteRate >> 16) & 0xFF);
  header[31] = (unsigned char)((byteRate >> 24) & 0xFF);

  header[32] = (unsigned char)(blockAlign & 0xFF);
  header[33] = (unsigned char)((blockAlign >> 8) & 0xFF);

  header[34] = (unsigned char)(g_bits & 0xFF);
  header[35] = (unsigned char)((g_bits >> 8) & 0xFF);

  memcpy(header + 36, "data", 4);
  header[40] = (unsigned char)(dataBytes & 0xFF);
  header[41] = (unsigned char)((dataBytes >> 8) & 0xFF);
  header[42] = (unsigned char)((dataBytes >> 16) & 0xFF);
  header[43] = (unsigned char)((dataBytes >> 24) & 0xFF);

  fseek(file, 0, SEEK_SET);
  fwrite(header, 1, sizeof(header), file);
}

/*
  The file the sound goes into is asked for.
*/
static void ChooseFile(HWND hwnd)
{
  NSAlert *alert = [[NSAlert alloc] init];
  [alert setMessageText:@"Save the sound of the player in a file"];
  [alert addButtonWithTitle:@"Save"];
  [alert addButtonWithTitle:@"Cancel"];

  NSSavePanel *panel = [NSSavePanel savePanel];
  [panel setNameFieldStringValue:@"winamp-output.wav"];
  UTType *kind = [UTType typeWithFilenameExtension:@"wav"];
  [panel setAllowedContentTypes:kind ? @[kind] : @[]];
  [panel setCanCreateDirectories:YES];

  if ([panel runModal] != NSModalResponseOK)
    return;

  NSString *path = [panel URL].path;
  if (!path || !path.length)
    return;

  /* the name of the file is made of the bytes of it */
  std::wstring wide = wideFromUtf8([path UTF8String], strlen([path UTF8String]));
  size_t at = 0;
  for (; wide[at] && at < sizeof(g_path) / sizeof(*g_path) - 1; at++)
    g_path[at] = wide[at];
  g_path[at] = 0;

  /* the name of the file is kept for the next time the player is started */
  WriteSetting();
}

void out_config(HWND hwnd)
{
  ChooseFile(hwnd);
}

void out_about(HWND hwnd)
{
  NSAlert *alert = [[NSAlert alloc] init];
  [alert setMessageText:@"Wave Output"];
  [alert setInformativeText:@"The sound of the player is written into a file of the system."];
  [alert addButtonWithTitle:@"OK"];
  [alert runModal];
}

void out_init()
{
  /* the name of the file the sound goes into is read out of the settings */
  ReadSetting();
}

void out_quit()
{
  if (g_file)
  {
    fclose(g_file);
    g_file = nullptr;
  }
}

int out_open(int samplerate, int numchannels, int bitspersamp, int bufferlenms, int prebufferms)
{
  if (g_file)
    fclose(g_file);

  g_file = nullptr;

  /*
    The sound goes into the file that is chosen.  When there is none, the
    place of the system tells where the sound is to be written, and the
    file of the sounds of the player in the folder of the user is the
    last place of it.
  */
  char narrow[1024];

  if (!g_path[0])
  {
    const char *fromEnvironment = getenv("WINAMP_WAVE_FILE");
    if (fromEnvironment && fromEnvironment[0])
    {
      size_t at = 0;
      while (fromEnvironment[at] && at < sizeof(narrow) / sizeof(*narrow) - 1)
      {
        narrow[at] = fromEnvironment[at];
        at++;
      }
      narrow[at] = 0;
    }
    else
    {
      const char *home = getenv("HOME");
      snprintf(narrow, sizeof(narrow), "%s/Winamp Output.wav", home ? home : ".");
    }
  }
  else
  {
    size_t at = 0;
    while (g_path[at] && at < sizeof(narrow) / sizeof(*narrow) - 1)
    {
      narrow[at] = (char)(g_path[at] & 0xFF);
      at++;
    }
    narrow[at] = 0;
  }

  g_file = fopen(narrow, "wb");
  if (!g_file)
    return 0;

  g_samplerate = samplerate;
  g_channels = numchannels;
  g_bits = bitspersamp;
  g_written = 0;

  /* the header of the file is written when the sound of it is over */
  WriteHeader(g_file, 0);

  return 1;
}

void out_close()
{
  if (!g_file)
    return;

  /* the header of the file has the size of the sound in it */
  WriteHeader(g_file, g_written);

  fclose(g_file);
  g_file = nullptr;
}

int out_write(char *buf, int len)
{
  if (!g_file || len <= 0)
    return 0;

  if (fwrite(buf, 1, (size_t)len, g_file) != (size_t)len)
    return -1;

  g_written += len;

  return 0;
}

int out_canwrite()
{
  /* the file takes all the sound of it at once */
  return 65536;
}

int out_isplaying()
{
  return g_file != nullptr;
}

int out_pause(int pause)
{
  g_paused = pause;
  return 0;
}

void out_setvolume(int volume)
{
}

void out_setpan(int pan)
{
}

void out_flush(int t)
{
  if (g_file)
    fflush(g_file);
}

int out_getoutputtime()
{
  if (!g_file)
    return 0;

  int blockAlign = g_channels * g_bits / 8;
  if (blockAlign < 1)
    return 0;

  return (g_written / blockAlign * 1000) / (g_samplerate ? g_samplerate : 44100);
}

int out_getwrittentime()
{
  return out_getoutputtime();
}

static Out_Module out = {
    OUT_VER,
    (char *)"Wave File Output " PI_VER,
    65,
    0, /* hmainwindow */
    0, /* hdllinstance */
    out_config,
    out_about,
    out_init,
    out_quit,
    out_open,
    out_close,
    out_write,
    out_canwrite,
    out_isplaying,
    out_pause,
    out_setvolume,
    out_setpan,
    out_flush,
    out_getoutputtime,
    out_getwrittentime};

extern "C" WASABI_PLUGIN_EXPORT Out_Module *winampGetOutModule()
{
  return &out;
}
