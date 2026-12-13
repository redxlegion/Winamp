/*
  Checks the playback of the songs of the flac.

  The engine of the playback asks the plugins which one reads a song, and
  the plugin of the flac is the one that reads the songs of the flac.  The
  test gives the song of the flac to the engine and watches what the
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
  const char *song = (argc > 2 ? argv[2] : "flac-test.flac");

  wchar_t *widePlugins = Wide(plugins);
  wchar_t *wideSong = Wide(song);

  Playback playback;
  playback.setPluginDirectory(widePlugins);

  /* the song of the flac is put in the list and it plays */
  const wchar_t *files[1] = { wideSong };
  playback.addFiles(files, 1);

  /* the song plays, the same way the client of windows plays it */
  playback.playFile(0);

  Check(playback.getFileCount() == 1, "the song of the flac is in the list of the player");
  Check(playback.isPlaying(), "the song of the flac plays");

  /* the song is opened in the thread of the sound, so the test waits for it */
  Check(WaitForTheSong(&playback), "the song of the flac is opened");

  /* the plugin of the flac is the one that reads the song */
  Check(playback.getLength() > 2900 && playback.getLength() < 3100,
        "the length of the song of the flac is about three seconds");

  /*
    The name of the song comes out of the comments of the file: it is the
    one who made it and the name of it, the same way the client of
    windows writes it.
  */
  wchar_t name[512];
  Check(playback.getSongName(name, 512), "the song of the flac has a name");
  Check(wcscmp(name, L"Test Artist - Flac Test Song") == 0,
        "the name of the song of the flac is the name in the file of it");

  /* the sound of the song */
  Check(playback.getSampleRate() == 44100, "the sample rate of the song of the flac is 44100");
  Check(playback.getBitrate() > 0, "the bitrate of the song of the flac is known");
  Check(playback.getChannels() == 2, "the song of the flac is in stereo");

  /* the time of the song goes on while it plays */
  usleep(300000);
  int time = playback.getTime();
  Check(time > 100, "the time of the song of the flac goes on while it plays");

  /* the place in the song follows the time */
  int position = playback.getPosition();
  Check(position > 0 && position < 256, "the place in the song of the flac follows the time");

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
    Check(highest > 0, "the spectrum of the song of the flac is made while it plays");
  }

  /* the song can be paused and played again */
  playback.pause();
  Check(playback.isPaused(), "the song of the flac is paused");
  Check(!playback.isPlaying(), "the song of the flac is not playing while it is paused");

  int pausedTime = playback.getTime();
  usleep(200000);
  Check(playback.getTime() == pausedTime, "the time of the song of the flac stands still while it is paused");

  playback.play();
  Check(playback.isPlaying(), "the song of the flac plays again after the pause");

  /* the song goes to the place that is asked for */
  playback.seek(2000);
  usleep(200000);
  Check(playback.getTime() > 1500, "the song of the flac goes to the place that is asked for");

  /* the song stops */
  playback.stop();
  Check(!playback.isPlaying(), "the song of the flac stops");
  Check(playback.getTime() == 0, "the time of the song of the flac is nothing after the stop");

  /*
    The song that is over goes back to the beginning by itself, the same
    way the client of windows does it: the player stops and the place of
    the song in the bar of the skin becomes the beginning again.
  */
  playback.playFile(0);
  usleep(3500000);
  playback.songEnded();
  Check(!playback.isPlaying(), "the player stops when the song of the flac is over");
  Check(playback.getTime() == 0, "the time of the song of the flac is nothing when it is over");
  Check(playback.getPosition() == 0,
        "the place of the song of the flac is the beginning when it is over");

  playback.shutdown();

  /*
    A song whose file is cut short: the length that the plugin tells is
    the one of the whole song, and the sound that is in the file ends
    before it, so the time of the song stops short of the length.  The
    player has to go on to the next song when the plugin says that it
    read the whole song, and not wait for a length that is never reached.
  */
  {
    const char *cut = "/tmp/winamp-flac-cut-test.flac";

    FILE *whole = fopen(song, "rb");
    FILE *part = fopen(cut, "wb");
    bool made = false;

    if (whole && part)
    {
      std::vector<char> bytes(65536);
      size_t read = 0;
      size_t written = 0;

      /* half of the file is written, so the sound of it ends before the length of the song */
      fseek(whole, 0, SEEK_END);
      const long size = ftell(whole);
      fseek(whole, 0, SEEK_SET);

      const size_t half = size > 0 ? (size_t)(size / 2) : 0;

      while ((read = fread(bytes.data(), 1, bytes.size(), whole)) > 0 && written < half)
      {
        size_t take = read;
        if (written + take > half)
          take = half - written;

        fwrite(bytes.data(), 1, take, part);
        written += take;
      }

      made = written > 0;
    }

    if (whole)
      fclose(whole);
    if (part)
      fclose(part);

    Check(made, "the song that is cut short is made");

    if (made)
    {
      wchar_t *wideCut = Wide(cut);

      Playback other;
      other.setPluginDirectory(widePlugins);

      const wchar_t *two[2] = { wideCut, wideSong };
      other.addFiles(two, 2);
      other.playFile(0);

      Check(WaitForTheSong(&other), "the song that is cut short is opened");

      for (int i = 0; i < 200 && other.getPlaylist()->getCurrent() == 0; i++)
      {
        other.songEnded();
        usleep(50000);
      }

      Check(other.getPlaylist()->getCurrent() == 1,
            "the next song plays when the plugin has read the whole song");

      other.stop();
      other.shutdown();

      free(wideCut);
      unlink(cut);
    }
  }

  free(widePlugins);
  free(wideSong);

  printf("%s\n", g_failures ? "FAIL" : "OK");
  return g_failures ? 1 : 0;
}
