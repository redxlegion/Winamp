/*
  The test of the buttons of the transport of the window of the playlist.

  At the right of the bar at the bottom of the window of the playlist
  there are the buttons of the song before, of the play, of the pause, of
  the stop, of the song after and of the files.  They are at the right of
  the window, so they move with it when the window is made another size.

  The test clicks every one of them and watches what the player does.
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
#include "../Src/Winamp/skin/skin_playlist_window.h"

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

/* the number of the times that the files were asked for */
static int g_filesAsked = 0;
static int g_foldersAsked = 0;
static int g_placesAsked = 0;

static void FilesAsked(void *context)
{
  g_filesAsked++;
}

static void FoldersAsked(void *context)
{
  g_foldersAsked++;
}

static void PlacesAsked(void *context)
{
  g_placesAsked++;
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

/*
  The place of the buttons of the transport, the way the client of
  windows has them: the one of the song before, the one of the play, the
  one of the pause, the one of the stop, the one of the song after and
  the one of the files.
*/
enum
{
  BUTTON_OF_THE_SONG_BEFORE = 0,
  BUTTON_OF_THE_PLAY = 1,
  BUTTON_OF_THE_PAUSE = 2,
  BUTTON_OF_THE_STOP = 3,
  BUTTON_OF_THE_SONG_AFTER = 4,
  BUTTON_OF_THE_FILES = 5
};

static int TransportX(int width, int button)
{
  int at = width - 144;

  switch (button)
  {
    case BUTTON_OF_THE_SONG_BEFORE: return at + 3;
    case BUTTON_OF_THE_PLAY: return at + 12;
    case BUTTON_OF_THE_PAUSE: return at + 22;
    case BUTTON_OF_THE_STOP: return at + 31;
    case BUTTON_OF_THE_SONG_AFTER: return at + 40;
    default: return at + 49;
  }
}

/*
  The mouse is put on a button of the transport and the button is
  pressed.
*/
static void ClickTransport(SkinPlaylistWindow *playlist, int button)
{
  int width = playlist->getWidth();
  int height = playlist->getHeight();

  int x = TransportX(width, button);
  int y = height - 12;

  playlist->wndProc(playlist->hwnd, WM_LBUTTONDOWN, 0, (LPARAM)((y << 16) | x));
  playlist->wndProc(playlist->hwnd, WM_LBUTTONUP, 0, (LPARAM)((y << 16) | x));
}

/*
  The buttons of the transport are checked, with the window of the size
  it has and with the window made another size.
*/
static void CheckTransport(SkinPlaylistWindow *playlist, Playback *playback,
                           Playlist *list, const wchar_t *song, int width)
{
  printf("=== the window of the list is %d wide ===\n", width);

  playlist->setSize(width, playlist->getHeight());
  list->setCurrent(0);

  /* the song plays */
  ClickTransport(playlist, BUTTON_OF_THE_PLAY);
  usleep(500000);
  Check(playback->isPlaying(), "the button of the play plays the song that is chosen");

  /* the song is paused */
  ClickTransport(playlist, BUTTON_OF_THE_PAUSE);
  usleep(200000);
  Check(playback->isPaused(), "the button of the pause pauses the song that plays");

  /* the song plays again */
  ClickTransport(playlist, BUTTON_OF_THE_PLAY);
  usleep(200000);
  Check(playback->isPlaying() && !playback->isPaused(),
        "the button of the play plays the song that is paused again");

  /* the song stops */
  ClickTransport(playlist, BUTTON_OF_THE_STOP);
  usleep(200000);
  Check(!playback->isPlaying(), "the button of the stop stops the song that plays");

  /* the song after */
  ClickTransport(playlist, BUTTON_OF_THE_SONG_AFTER);
  usleep(200000);
  Check(list->getCurrent() == 1, "the button of the song after chooses the song after it");

  /* the song before */
  ClickTransport(playlist, BUTTON_OF_THE_SONG_BEFORE);
  usleep(200000);
  Check(list->getCurrent() == 0, "the button of the song before chooses the song before it");

  /* the files */
  int files = g_filesAsked;
  ClickTransport(playlist, BUTTON_OF_THE_FILES);
  Check(g_filesAsked == files + 1, "the button of the files asks for the files to play");
}

int main(int argc, char **argv)
{
  setvbuf(stdout, NULL, _IONBF, 0);

  const char *skin = (argc > 1 ? argv[1] : ".");
  const char *plugins = (argc > 2 ? argv[2] : "plugins");
  const char *song = (argc > 3 ? argv[3] : "/tmp/winamp-playlist-transport-test.wav");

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

    window.openPlaylist();

    SkinPlaylistWindow *playlist = window.getPlaylistWindow();
    if (!playlist || !playlist->hwnd)
    {
      printf("FAIL: cannot make the window of the list of the songs\n");
      return 1;
    }

    /* the files of the list are asked for by the test, not by the system */
    playlist->setOnAddFiles(FilesAsked, nullptr);
    playlist->setOnAddFolder(FoldersAsked, nullptr);
    playlist->setOnAddURL(PlacesAsked, nullptr);

    Playlist *list = playback.getPlaylist();
    list->clear();
    list->addFile(wideSong);
    list->addFile(L"/Music/two.mp3");
    list->addFile(L"/Music/three.mp3");

    CheckTransport(playlist, &playback, list, wideSong, PLAYLIST_WINDOW_WIDTH);
    CheckTransport(playlist, &playback, list, wideSong, PLAYLIST_WINDOW_WIDTH + 75);

    unlink(song);

    if (g_failures)
    {
      printf("FAIL: %d of the checks of the buttons of the transport are not right\n", g_failures);
      return 1;
    }

    printf("OK\n");
  }
  return 0;
}
