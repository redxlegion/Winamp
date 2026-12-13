/*
  Checks the keys of the keyboard of the player.

  The client of windows has keys for the transport of the player, for the
  windows of it and for the options of it.  The test presses them and
  watches what the player does.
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
  memset(header, 0, sizeof(header));
  memcpy(header, "RIFF", 4); // NOLINT(bugprone-not-null-terminated-result)
  header[4] = (unsigned char)(dataBytes + 36);
  memcpy(header + 8, "WAVEfmt ", 8); // NOLINT(bugprone-not-null-terminated-result)
  header[16] = 16;
  header[20] = 1;
  header[22] = 2;
  header[24] = (unsigned char)(rate & 0xFF);
  header[25] = (unsigned char)((rate >> 8) & 0xFF);
  header[28] = (unsigned char)((rate * 4) & 0xFF);
  header[32] = 4;
  header[34] = 16;
  memcpy(header + 36, "data", 4); // NOLINT(bugprone-not-null-terminated-result)
  header[40] = (unsigned char)(dataBytes & 0xFF);
  header[41] = (unsigned char)((dataBytes >> 8) & 0xFF);

  fwrite(header, 1, sizeof(header), file);

  for (int i = 0; i < samples; i++)
  {
    short sample = (short)(sin(i * 0.1) * 8000);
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

/*
  The key of the keyboard is pressed in the window of the player.  The
  keys that are held down come with the message of the key, in the upper
  bits of its parameter.
*/
static void PressKey(SkinWindow *window, wchar_t key, int modifiers)
{
  window->wndProc(window->hwnd, WM_CHAR, (WPARAM)key,
                  (LPARAM)(((modifiers & 0xFFFF) << 16) & 0xFFFFFFFF));
}

int main(int argc, char **argv)
{
  const char *skin = (argc > 1 ? argv[1] : "resource");
  const char *plugins = (argc > 2 ? argv[2] : "plugins");
  const char *song = (argc > 3 ? argv[3] : "/tmp/winamp-keys-test.wav");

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

    /* the keys of the player are only taken while the player is in front */
    [NSApp activateIgnoringOtherApps:YES];

    /*
      The letters of the keys of the player are only taken while the
      player has the keyboard of the system.  A session that has no
      active application has no window with the keyboard, so the letters
      of the keys cannot be tried there.  The keys that carry a
      modifier are taken whatever the focus of the window is, and they
      are tried in any session.
    */
    bool hasKeyboard = [NSApp isActive];

    Playback playback;
    playback.setPluginDirectory(widePlugins);
    window.setPlayback(&playback);

    /* the song of the test is put in the list of the player */
    const wchar_t *files[1] = { wideSong };
    playback.addFiles(files, 1);

    if (hasKeyboard)
    {
      /* the song plays with the key of it */
      PressKey(&window, L'X', 0);
      usleep(400000);
      Check(playback.isPlaying(), "the key of the song plays it");

      /* the song is paused with the key of it */
      PressKey(&window, L'C', 0);
      usleep(200000);
      Check(playback.isPaused(), "the key of the song pauses it");

      /* the song plays again with the key of it */
      PressKey(&window, L'X', 0);
      usleep(300000);
      Check(playback.isPlaying() && !playback.isPaused(), "the key of the song plays it again");

      /* the song stops with the key of it */
      PressKey(&window, L'V', 0);
      usleep(200000);
      Check(!playback.isPlaying(), "the key of the song stops it");
    }
    else
    {
      printf("skip: the session has no active application, the letters of the keys are not tried\n");
    }

    /* the player stops after the song that plays with the control key */
    PressKey(&window, L'V', KEY_MOD_CONTROL);
    Check(playback.isStopAfterCurrent(), "the control key and the key of the song stop it after it");
    PressKey(&window, L'V', KEY_MOD_CONTROL);
    Check(!playback.isStopAfterCurrent(), "the control key and the key of the song begin again");

    /* the window of the list of the songs is opened with the alt key */
    Check(!window.isPlaylistOpen(), "the window of the list of the songs is closed at the start");
    PressKey(&window, L'E', KEY_MOD_ALT);
    Check(window.isPlaylistOpen(), "the alt key and the key of the list open it");
    PressKey(&window, L'E', KEY_MOD_ALT);
    Check(!window.isPlaylistOpen(), "the alt key and the key of the list close it");

    /* the window of the equalizer is opened with the alt key */
    PressKey(&window, L'G', KEY_MOD_ALT);
    Check(window.isEqualizerOpen(), "the alt key and the key of the equalizer open it");
    PressKey(&window, L'G', KEY_MOD_ALT);
    Check(!window.isEqualizerOpen(), "the alt key and the key of the equalizer close it");

    /* the window of the player follows the mouse with the control key */
    {
      SkinState *state = window.getSkin()->getState();
      int before = state->easyMove;

      PressKey(&window, L'E', KEY_MOD_CONTROL);
      Check(state->easyMove != before, "the control key and the key of it change the easy move");

      PressKey(&window, L'E', KEY_MOD_CONTROL);
      Check(state->easyMove == before, "the control key and the key of it change it back");
    }

    /* the window is always in front with the control key */
    {
      bool before = window.isAlwaysOnTop();

      PressKey(&window, L'A', KEY_MOD_CONTROL);
      Check(window.isAlwaysOnTop() != before, "the control key and the key of it put the window in front");

      PressKey(&window, L'A', KEY_MOD_CONTROL);
      Check(window.isAlwaysOnTop() == before, "the control key and the key of it take it from the front");
    }

    /* the window is twice the size with the control key */
    {
      bool before = window.isDoubleSize();

      PressKey(&window, L'D', KEY_MOD_CONTROL);
      Check(window.isDoubleSize() != before, "the control key and the key of it make the window twice the size");

      PressKey(&window, L'D', KEY_MOD_CONTROL);
      Check(window.isDoubleSize() == before, "the control key and the key of it make it the size it was");
    }

    /* the time that is left with the control key */
    {
      bool before = window.isTimeLeftMode();

      PressKey(&window, L'T', KEY_MOD_CONTROL);
      Check(window.isTimeLeftMode() != before, "the control key and the key of it change the time");

      PressKey(&window, L'T', KEY_MOD_CONTROL);
      Check(window.isTimeLeftMode() == before, "the control key and the key of it change it back");
    }

    /* the list begins again when it is over with the key of it */
    if (hasKeyboard)
    {
      SkinState *state = window.getSkin()->getState();
      int before = state->repeat;

      PressKey(&window, L'R', 0);
      Check(state->repeat != before, "the key of the repeat changes it");

      PressKey(&window, L'R', 0);
      Check(state->repeat == before, "the key of the repeat changes it back");
    }

    /* the songs play in a random order with the key of it */
    if (hasKeyboard)
    {
      SkinState *state = window.getSkin()->getState();
      int before = state->shuffle;

      PressKey(&window, L'S', 0);
      Check(state->shuffle != before, "the key of the shuffle changes it");

      PressKey(&window, L'S', 0);
      Check(state->shuffle == before, "the key of the shuffle changes it back");
    }
  }

  printf("%s\n", g_failures ? "FAIL" : "OK");
  return g_failures ? 1 : 0;
}
