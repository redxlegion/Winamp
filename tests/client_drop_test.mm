/*
  Checks that a song that is dropped on the window of the player plays.

  The test drops a song on the window of the player, the same way as the
  window server does it, and watches what the player does with it: the
  song goes into the list, it plays, and the skin shows what is playing.
*/

#include <bfc/std_math.h>

#define ThreadID CarbonThreadID
#import <AppKit/AppKit.h>
#undef ThreadID

#undef MAX
#undef MIN
#undef ABS

#include <precomp.h>
#include <api/wnd/api_window.h>
#include <bfc/wasabi_std_wnd.h>

#include <stdio.h>
#include <string.h>
#include <wchar.h>

#include <unistd.h>

#include "../Src/Winamp/skin/skin_window.h"

#include "mockdrag.h"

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
  /* the output is not held back, so that the place of a crash is known */
  setvbuf(stdout, NULL, _IONBF, 0);

  const char *skin = (argc > 1 ? argv[1] : ".");
  const char *plugins = (argc > 2 ? argv[2] : "plugins");
  const char *song = (argc > 3 ? argv[3] : "/tmp/winamp-drop-test.wav");

  @autoreleasepool
  {
    if (!WriteWave(song, 3000, 44100))
    {
      printf("FAIL: cannot make the song of the test\n");
      return 1;
    }

    NSApplication *app = [NSApplication sharedApplication];
    [app setActivationPolicy:NSApplicationActivationPolicyRegular];
    [app finishLaunching];

    wchar_t wideSkin[1024];
    wchar_t widePlugins[1024];
    wchar_t wideSong[1024];

    size_t at = 0;
    for (; skin[at] && at < 1023; at++) wideSkin[at] = (wchar_t)(unsigned char)skin[at];
    wideSkin[at] = 0;

    at = 0;
    for (; plugins[at] && at < 1023; at++) widePlugins[at] = (wchar_t)(unsigned char)plugins[at];
    widePlugins[at] = 0;

    at = 0;
    for (; song[at] && at < 1023; at++) wideSong[at] = (wchar_t)(unsigned char)song[at];
    wideSong[at] = 0;

    SkinWindow window;
    if (!window.create(wideSkin, wideSkin))
    {
      printf("FAIL: cannot make the window of the player\n");
      return 1;
    }

    Playback playback;
    playback.setPluginDirectory(widePlugins);
    window.setPlayback(&playback);

    Check(playback.getFileCount() == 0, "the list of the songs is empty at the start");

    /* the song is dropped on the window of the player */
    NSPasteboard *pasteboard = [NSPasteboard pasteboardWithUniqueName];
    [pasteboard clearContents];
    NSString *path = [NSString stringWithUTF8String:song];
    if (!path)
    {
      printf("FAIL: the name of the song is not utf-8\n");
      return 1;
    }
    [pasteboard writeObjects:@[ [NSURL fileURLWithPath:path] ]];

    MockDrag *drag = [[MockDrag alloc] init];
    [drag setPasteboard:pasteboard];

    NSWindow *nswin = (__bridge NSWindow *)window.hwnd;
    NSView *view = nswin.contentView;
    if (!view)
    {
      printf("FAIL: the window of the player has no view\n");
      return 1;
    }

    if (![view performDragOperation:drag])
    {
      printf("FAIL: the window of the player does not take the drop\n");
      return 1;
    }

    Check(playback.getFileCount() == 1, "the song that was dropped is in the list of the player");

    if (playback.getFileCount())
    {
      const wchar_t *file = playback.getFile(0);
      Check(file && wcscmp(file, wideSong) == 0, "the song in the list is the one that was dropped");
    }

    /* the song plays */
    usleep(1400000);
    Check(playback.isPlaying(), "the song that was dropped plays");
    Check(playback.getTime() > 0, "the time of the song goes on");

    /* the skin shows what is playing */
    window.refresh();

    const SkinState *state = window.getSkin()->getState();

    /* the name of the song is the name of the file, without the
       directory and without the ending */
    wchar_t expectedName[512];
    const wchar_t *nameStart = wideSong;
    for (const wchar_t *c = wideSong; *c; c++)
    {
      if (*c == '/' || *c == '\\')
        nameStart = c + 1;
    }
    swprintf(expectedName, 512, L"%ls", nameStart);
    for (int i = 0; expectedName[i]; i++)
    {
      if (expectedName[i] == '.')
      {
        expectedName[i] = 0;
        break;
      }
    }

    Check(wcscmp(state->songTitle, expectedName) == 0,
          "the skin shows the name of the song");
    Check(state->playState == 1, "the skin shows that the player is playing");
    Check(state->seconds > 0 || state->minutes > 0, "the skin shows the time of the song");
    Check(state->position > 0, "the skin shows the place in the song");

    /* the song can be stopped with the button of the transport */
    window.wndProc(window.hwnd, WM_LBUTTONDOWN, 0, (LPARAM)((97 << 16) | 95));
    window.wndProc(window.hwnd, WM_LBUTTONUP, 0, (LPARAM)((97 << 16) | 95));
    Check(!playback.isPlaying(), "the button of the transport stops the song");

    /*
      The shift key is held down when the song is dropped on the window
      of the player: the song goes into the list of the songs and
      nothing plays.
    */
    char secondSong[1024];
    snprintf(secondSong, sizeof(secondSong), "%s-second", song);

    if (!WriteWave(secondSong, 3000, 44100))
    {
      printf("FAIL: cannot make the second song of the test\n");
      return 1;
    }

    wchar_t wideSecondSong[1024];
    at = 0;
    for (; secondSong[at] && at < 1023; at++) wideSecondSong[at] = (wchar_t)(unsigned char)secondSong[at];
    wideSecondSong[at] = 0;

    std::vector<std::wstring> dropped;
    dropped.push_back(wideSecondSong);

    window.handleDroppedFiles(dropped, MK_SHIFT);

    Check(playback.getFileCount() == 2, "the second song that was dropped is in the list");

    if (playback.getFileCount() == 2)
    {
      const wchar_t *file = playback.getFile(1);
      Check(file && wcscmp(file, wideSecondSong) == 0,
            "the second song that was dropped is at the end of the list");
    }

    Check(!playback.isPlaying(),
          "nothing plays when the song is dropped with the shift key held down");

    printf("%s\n", g_failures ? "FAIL" : "OK");
    return g_failures ? 1 : 0;
  }
}
