/*
  Checks the playback of the songs of the ogg.

  The engine of the playback asks the plugins which one reads a song, and
  the plugin of the ogg is the one that reads the songs of the ogg.  The
  test gives the song of the ogg to the engine and watches what the
  engine says about it: how long it is, where the song is, and what the
  name of it is.
*/

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <wchar.h>

#include <unistd.h>

#include "../Src/Winamp/playback/playback.h"

static int g_failures = 0;


/*
  The song is opened in the thread of the sound, so that the player is
  not held up by the opening of it.  The test waits for the song to be
  there.
*/
static bool WaitForTheSong(Playback *playback)
{
  for (int i = 0; i < 300; i++)
  {
    if (playback->getLength() > 0)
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

int main(int argc, char **argv)
{
  const char *plugins = (argc > 1 ? argv[1] : "plugins");
  const char *song = (argc > 2 ? argv[2] : "ogg-test.ogg");

  wchar_t *widePlugins = Wide(plugins);
  wchar_t *wideSong = Wide(song);

  Playback playback;
  playback.setPluginDirectory(widePlugins);

  /* the song of the ogg is put in the list and it plays */
  const wchar_t *files[1] = { wideSong };
  playback.addFiles(files, 1);

  /* the song plays, the same way the client of windows plays it */
  playback.playFile(0);

  Check(playback.getFileCount() == 1, "the song of the ogg is in the list of the player");
  Check(playback.isPlaying(), "the song of the ogg plays");

  /* the song is opened in the thread of the sound, so the test waits for it */
  Check(WaitForTheSong(&playback), "the song of the ogg is opened");

  /* the plugin of the ogg is the one that reads the song */
  Check(playback.getLength() > 800 && playback.getLength() < 1200,
        "the length of the song of the ogg is about one second");

  /* the name of the song comes out of the comments of the file */
  wchar_t name[512];
  Check(playback.getSongName(name, 512), "the song of the ogg has a name");
  Check(wcscmp(name, L"Ogg Test Song") == 0,
        "the name of the song of the ogg is the name in the file of it");

  /* the sound of the song */
  Check(playback.getSampleRate() == 44100, "the sample rate of the song of the ogg is 44100");
  Check(playback.getBitrate() > 0, "the bitrate of the song of the ogg is known");
  Check(playback.getChannels() == 2, "the song of the ogg is in stereo");

  /* the time of the song goes on while it plays */
  usleep(300000);
  int time = playback.getTime();
  Check(time > 100, "the time of the song of the ogg goes on while it plays");

  /* the place in the song follows the time */
  int position = playback.getPosition();
  Check(position > 0 && position < 256, "the place in the song of the ogg follows the time");

  /* the sound of the song is made into the bands of the analyser */
  {
    playback.updateSpectrum();

    const int *bands = playback.getSpectrum();
    int highest = 0;
    for (int i = 0; i < SPECTRUM_BANDS; i++)
    {
      if (bands[i] > highest)
        highest = bands[i];
    }
    Check(highest > 0, "the spectrum of the song of the ogg is made while it plays");
  }

  /* the song can be paused and played again */
  playback.pause();
  Check(playback.isPaused(), "the song of the ogg is paused");
  Check(!playback.isPlaying(), "the song of the ogg is not playing while it is paused");

  int pausedTime = playback.getTime();
  usleep(200000);
  Check(playback.getTime() == pausedTime, "the time of the song of the ogg stands still while it is paused");

  playback.play();
  Check(playback.isPlaying(), "the song of the ogg plays again after the pause");

  /* the song goes to the place that is asked for */
  playback.seek(600);
  usleep(200000);
  Check(playback.getTime() > 400, "the song of the ogg goes to the place that is asked for");

  /* the song stops */
  playback.stop();
  Check(!playback.isPlaying(), "the song of the ogg stops");
  Check(playback.getTime() == 0, "the time of the song of the ogg is nothing after the stop");

  /*
    The song that is over goes back to the beginning by itself, the same
    way the client of windows does it: the player stops and the place of
    the song in the bar of the skin becomes the beginning again.
  */
  playback.playFile(0);
  usleep(2500000);
  playback.songEnded();
  Check(!playback.isPlaying(), "the player stops when the song of the ogg is over");
  Check(playback.getTime() == 0, "the time of the song of the ogg is nothing when it is over");
  Check(playback.getPosition() == 0,
        "the place of the song of the ogg is the beginning when it is over");

  playback.shutdown();

  free(widePlugins);
  free(wideSong);

  printf("%s\n", g_failures ? "FAIL" : "OK");
  return g_failures ? 1 : 0;
}
