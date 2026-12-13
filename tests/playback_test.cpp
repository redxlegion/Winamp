/*
  Checks the playback of the player.

  The engine of the playback loads the plugins of the player and drives
  them.  The test makes a song, gives it to the engine and watches what
  the engine says about it: how long it is, where the song is, and what
  the name of it is.
*/

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <wchar.h>

#include <unistd.h>

#include "../Src/Winamp/playback/playback.h"
#include "../Src/Winamp/text.h"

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

/*
  Writes a wave file with a tone in it.  The wave format is the simplest
  one there is: the header, and the samples of the two channels.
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
  header[20] = 1;   /* the wave format of the file */
  header[21] = 0;
  header[22] = 2;   /* the number of the channels */
  header[23] = 0;
  header[24] = (unsigned char)(rate & 0xFF);
  header[25] = (unsigned char)((rate >> 8) & 0xFF);
  header[26] = (unsigned char)((rate >> 16) & 0xFF);
  header[27] = (unsigned char)((rate >> 24) & 0xFF);
  header[28] = (unsigned char)((rate * 4) & 0xFF);
  header[29] = (unsigned char)(((rate * 4) >> 8) & 0xFF);
  header[30] = (unsigned char)(((rate * 4) >> 16) & 0xFF);
  header[31] = (unsigned char)(((rate * 4) >> 24) & 0xFF);
  header[32] = 4;  /* the number of the bytes of a sample */
  header[33] = 0;
  header[34] = 16; /* the number of the bits of a sample */
  header[35] = 0;
  memcpy(header + 36, "data", 4);
  header[40] = (unsigned char)(dataBytes & 0xFF);
  header[41] = (unsigned char)((dataBytes >> 8) & 0xFF);
  header[42] = (unsigned char)((dataBytes >> 16) & 0xFF);
  header[43] = (unsigned char)((dataBytes >> 24) & 0xFF);

  fwrite(header, 1, sizeof(header), file);

  /* a tone of 440 hertz */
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
  const char *plugins = (argc > 1 ? argv[1] : "plugins");
  const char *song = (argc > 2 ? argv[2] : "/tmp/winamp-playback-test.wav");

  if (!WriteWave(song, 2000, 44100))
  {
    printf("FAIL: cannot make the song of the test\n");
    return 1;
  }

  std::wstring widePluginsText = WideFromUtf8(plugins);
  wchar_t widePlugins[1024];
  size_t at = 0;
  for (; widePluginsText[at] && at < sizeof(widePlugins) / sizeof(*widePlugins) - 1; at++)
    widePlugins[at] = widePluginsText[at];
  widePlugins[at] = 0;

  std::wstring wideSongText = WideFromUtf8(song);
  wchar_t wideSong[1024];
  at = 0;
  for (; wideSongText[at] && at < sizeof(wideSong) / sizeof(*wideSong) - 1; at++)
    wideSong[at] = wideSongText[at];
  wideSong[at] = 0;

  Playback playback;
  playback.setPluginDirectory(widePlugins);

  Check(playback.getFileCount() == 0, "the list of the songs is empty at the start");

  /* the song is put in the list, and it starts to play */
  const wchar_t *files[1] = { wideSong };
  playback.addFiles(files, 1);

  /* the song plays, the same way the client of windows plays it */
  playback.playFile(0);

  Check(playback.getFileCount() == 1, "the song is in the list of the player");
  Check(playback.isPlaying(), "the song is playing");

  /* the song is opened in the thread of the sound, so the test waits for it */
  Check(WaitForTheSong(&playback), "the song of the test is opened");

  /* the length of the song comes from the plugin of the input */
  int length = playback.getLength();
  Check(length > 1800 && length < 2200, "the length of the song is about two seconds");

  /* the name of the song is the name of the file */
  wchar_t name[512];
  Check(playback.getSongName(name, 512), "the song has a name");
  if (name[0])
  {
    wchar_t expected[512];
    const wchar_t *start = wideSong;
    for (const wchar_t *c = wideSong; *c; c++)
    {
      if (*c == '/' || *c == '\\')
        start = c + 1;
    }
    swprintf(expected, 512, L"%ls", start);

    /* the name is without the ending of the file */
    for (int i = 0; expected[i]; i++)
    {
      if (expected[i] == '.')
      {
        expected[i] = 0;
        break;
      }
    }

    Check(wcscmp(name, expected) == 0, "the name of the song is the name of the file");
  }

  /* the sound of the song */
  Check(playback.getSampleRate() == 44100, "the sample rate of the song is 44100");
  Check(playback.getBitrate() > 0, "the bitrate of the song is known");

  /* the time of the song goes on while it plays */
  usleep(300000);
  int time = playback.getTime();
  Check(time > 100, "the time of the song goes on while it plays");

  /* the spectrum of the sound is made while it plays */
  {
    /*
      The sound is taken apart in the thread that draws the window, the
      same way the client of windows takes it apart in the thread of the
      analyser.
    */
    playback.updateSpectrum();

    const int *bands = playback.getSpectrum();
    int highest = 0;
    for (int i = 0; i < SPECTRUM_BANDS; i++)
    {
      if (bands[i] > highest)
        highest = bands[i];
    }
    Check(highest > 0, "the spectrum of the sound is made while it plays");

    /*
      The sound of the test is a tone of 440 hertz, and the bands of the
      analyser are in the scale of the notes of the music: the sound of
      the tone has to be in the bands of the low notes, and the bands of
      the high notes have to be quiet.
    */
    int lowSum = 0;
    int highSum = 0;
    for (int i = 0; i < SPECTRUM_BANDS; i++)
    {
      if (i < SPECTRUM_BANDS / 3)
        lowSum += bands[i];
      else if (i > SPECTRUM_BANDS * 2 / 3)
        highSum += bands[i];
    }
    Check(lowSum > highSum,
          "the sound of the tone is in the bands of the low notes");

    /*
      The size of the bands follows the size of the sound, the same way
      the client of windows has it.
    */
    {
      Spectrum quiet;
      Spectrum loud;

      std::vector<short> samples;

      /* the sound of the test, but only a third of it */
      for (int i = 0; i < 4410; i++)
      {
        double phase = 2.0 * 3.14159265358979 * 440.0 * i / 44100.0;
        short sample = (short)(sin(phase) * 10000.0);
        samples.push_back(sample);
        samples.push_back(sample);
      }

      quiet.process(&samples[0], (int)samples.size() / 2, 2, 44100);
      quiet.update();

      /* the same sound, but three times as big */
      for (size_t i = 0; i < samples.size(); i++)
        samples[i] = (short)(samples[i] * 3);

      loud.process(&samples[0], (int)samples.size() / 2, 2, 44100);
      loud.update();

      int quietHighest = 0;
      int loudHighest = 0;
      for (int i = 0; i < SPECTRUM_BANDS; i++)
      {
        if (quiet.bands()[i] > quietHighest)
          quietHighest = quiet.bands()[i];
        if (loud.bands()[i] > loudHighest)
          loudHighest = loud.bands()[i];
      }

      Check(quietHighest > 0 && loudHighest > quietHighest,
            "the bands of the sound are as big as the sound is");
    }
  }

  /* the place in the song follows the time */
  int position = playback.getPosition();
  Check(position > 0 && position < 256, "the place in the song follows the time");

  /* the song can be paused and played again */
  playback.pause();
  Check(playback.isPaused(), "the song is paused");
  Check(!playback.isPlaying(), "the song is not playing while it is paused");

  int pausedTime = playback.getTime();
  usleep(200000);
  Check(playback.getTime() == pausedTime, "the time of the song stands still while it is paused");

  playback.play();
  Check(playback.isPlaying(), "the song plays again after the pause");

  /*
    The place in the song starts again when the song is played again, for
    the clock of the sound is emptied then.
  */
  Check(playback.getPosition() > 0, "the place in the song goes on");

  playback.playFile(0);
  usleep(300000);
  Check(playback.getPosition() < 128,
        "the place in the song starts again with the song");

  /* the volume of the player is the volume of the sound */
  playback.setVolume(100);
  Check(playback.getVolume() == 100, "the volume of the player is the one that was set");

  /*
    The equalizer of the player changes the samples of the song while it
    plays.  The plugin of the input gives the samples to the player, and
    the number of the samples that it gives is the number of the samples
    of one channel, the same way the client of windows does it.
  */
  Equalizer *bands = playback.getEqualizer();
  Check(!bands->isEnabled(), "the equalizer is off at the start");

  bands->setEnabled(true);
  bands->setBand(0, 63);
  usleep(300000);
  Check(bands->isEnabled(), "the equalizer is on while the song plays");
  Check(playback.isPlaying(), "the song plays with the equalizer on");
  Check(playback.getTime() > 0, "the song goes on with the equalizer on");

  bands->setEnabled(false);

  /*
    The sound of the player is put into one channel when the switch of it
    is on, the same way the client of windows does it.
  */
  {
    short samples[8] = {100, 300, -200, 600, 50, 50, 50, 50};

    playback.setForceMono(true);
    Check(playback.isForceMono(), "the switch of the sound into one channel is on");

    playback.doSamples(samples, 4, 16, 2, 44100);

    Check(samples[0] == 200 && samples[1] == 200,
          "the sound of the player is put into one channel");
    Check(samples[2] == 200 && samples[3] == 200,
          "the sound of the player is put into one channel in every sample");
    Check(samples[4] == 50 && samples[5] == 50,
          "the sound of the player is left as it is when it is in one channel");

    playback.setForceMono(false);
    Check(!playback.isForceMono(), "the switch of the sound into one channel is off");

    samples[0] = 100;
    samples[1] = 300;
    playback.doSamples(samples, 1, 16, 2, 44100);
    Check(samples[0] == 100 && samples[1] == 300,
          "the sound of the player is left as it is when the switch of it is off");
  }

  /*
    The song that is over goes back to the beginning by itself, the same
    way the client of windows does it: the player stops and the place of
    the song in the bar of the skin becomes the beginning again.
  */
  playback.playFile(0);
  usleep(2500000);
  playback.songEnded();
  Check(!playback.isPlaying(), "the player stops when the song is over");
  Check(playback.getTime() == 0, "the time of the song is nothing when the song is over");
  Check(playback.getPosition() == 0,
        "the place of the song is the beginning when the song is over");

  /* the song can be stopped */
  playback.stop();
  Check(!playback.isPlaying(), "the song stops");
  Check(playback.getTime() == 0, "the time of the song is nothing after the stop");

  /*
    The song stays the one it was in the list after the stop, the same
    way the client of windows keeps it, so the play button plays it
    again.
  */
  {
    Playlist *list = playback.getPlaylist();
    list->clear();
    list->addFile(wideSong);
    list->addFile(wideSong);

    playback.playFile(0);
    usleep(300000);
    playback.stop();

    Check(list->getCurrent() == 0, "the song stays the one it was after the stop");

    playback.play();
    Check(playback.isPlaying(), "the song plays again after the stop");
    Check(list->getCurrent() == 0, "the song that plays is the same one after the stop");

    /*
      The song begins again when the play button is pressed while it
      plays, the same way the client of windows does it.
    */
    usleep(300000);
    int before = playback.getTime();
    Check(before > 0, "the song goes on while it plays");

    playback.play();
    usleep(100000);
    Check(playback.getTime() < before,
          "the song begins again when the play button is pressed while it plays");

    /* the pause button does nothing when the player is stopped */
    playback.stop();
    playback.pause();
    Check(!playback.isPaused(), "the song is not paused when the player is stopped");

    /*
      The next song plays when the next button is pressed, and the list
      begins again when the repeat is on, the same way the client of
      windows goes to the next song.
    */
    playback.playFile(0);
    usleep(200000);
    playback.next();
    Check(list->getCurrent() == 1, "the next song plays when the next button is pressed");

    playback.next();
    Check(list->getCurrent() == 1,
          "the song stays the same one when the list is over and the repeat is off");

    playback.setRepeat(true);
    playback.next();
    Check(list->getCurrent() == 0, "the list begins again when the repeat is on");

    playback.setRepeat(false);
    playback.stop();
  }

  /*
    The songs that are ten songs away play, the same way the client of
    windows plays them.
  */
  {
    Playlist *list = playback.getPlaylist();
    list->clear();

    for (int i = 0; i < 12; i++)
    {
      wchar_t name[64];
      swprintf(name, 64, L"/tmp/song %d.mp3", i);
      list->addFile(name);
    }

    playback.playFile(0);

    playback.jumpForward(10);
    Check(list->getCurrent() == 10,
          "the song that is ten songs away plays");

    playback.jumpBack(10);
    Check(list->getCurrent() == 0,
          "the song that is ten songs back plays");

    /* the first song of the list plays */
    playback.jumpForward(5);
    playback.first();
    Check(list->getCurrent() == 0, "the first song of the list plays");

    /* the last song of the list plays */
    playback.last();
    Check(list->getCurrent() == 11, "the last song of the list plays");

    playback.stop();
  }

  /*
    The player stops when the song that plays is over and the switch of
    the stop after it is on, the same way the client of windows stops.
  */
  {
    Playlist *list = playback.getPlaylist();
    list->clear();
    list->addFile(wideSong);
    list->addFile(wideSong);

    playback.playFile(0);
    playback.setStopAfterCurrent(true);
    Check(playback.isStopAfterCurrent(),
          "the player stops after the song that plays");

    usleep(2500000);
    playback.songEnded();

    Check(!playback.isPlaying(), "the player stops when the song that plays is over");
    Check(!playback.isStopAfterCurrent(),
          "the switch of the stop after the song is off again");
    Check(list->getCurrent() == 0,
          "the song that plays stays the one it was after the stop");
  }

  /*
    The list of the songs does not go on by itself when the song is over
    and the switch of the manual advance is on, the same way the client
    of windows does it.
  */
  {
    Playlist *list = playback.getPlaylist();
    list->clear();
    list->addFile(wideSong);
    list->addFile(wideSong);

    playback.setManualAdvance(true);
    Check(playback.isManualAdvance(), "the switch of the manual advance is on");

    playback.playFile(0);
    usleep(2500000);
    playback.songEnded();

    Check(!playback.isPlaying(),
          "the player stops when the song that plays is over and the manual advance is on");
    Check(list->getCurrent() == 0,
          "the song that plays stays the one it was when the player stopped");

    /*
      The list of the songs goes on when the repeat is on, the same way
      the client of windows goes on.
    */
    playback.setRepeat(true);
    playback.playFile(0);
    usleep(2500000);
    playback.songEnded();

    Check(playback.isPlaying(),
          "the next song plays when the repeat is on and the manual advance is on");

    playback.setRepeat(false);
    playback.setManualAdvance(false);
    playback.stop();
  }

  /*
    The songs play in a random order when the switch of the shuffle is
    on, the same way the client of windows plays them.
  */
  {
    Playlist *list = playback.getPlaylist();
    list->clear();
    list->addFile(wideSong);
    list->addFile(wideSong);
    list->addFile(wideSong);

    playback.setShuffle(true);
    Check(playback.isShuffle(), "the switch of the shuffle is on");

    playback.playFile(0);
    usleep(2500000);
    playback.songEnded();

    /*
      The song that plays after the one that is over is not the one that
      was playing, for the songs play in a random order.  The song that
      plays may be the same one when the list has only one song in it.
    */
    Check(playback.isPlaying(), "a song plays when the song that plays is over");
    Check(list->getCurrent() != 0 || list->getCount() == 1,
          "the songs play in a random order when the shuffle is on");

    playback.setShuffle(false);
    playback.stop();
  }

  /* a song that is not there does not stop the player */
  int songsBefore = playback.getFileCount();
  const wchar_t *missing[1] = { L"/tmp/winamp-there-is-no-such-song.mp3" };
  playback.addFiles(missing, 1);
  Check(playback.getFileCount() == songsBefore + 1, "the song that is not there is in the list");

  /*
    The songs that are put in the list are put in it in the order of
    their names, when the switch of it is on, the same way the client of
    windows does it.
  */
  {
    playback.getPlaylist()->clear();

    const wchar_t *unsorted[3] = {L"/tmp/C Song.mp3", L"/tmp/A Song.mp3",
                                  L"/tmp/B Song.mp3"};

    playback.setSortFilesByName(true);
    Check(playback.isSortFilesByName(),
          "the switch of the order of the songs that are put in the list is on");

    playback.addFiles(unsorted, 3);

    Playlist *list = playback.getPlaylist();
    Check(list->getCount() == 3, "the three songs are in the list of the player");
    Check(wcscmp(list->getFile(0), L"/tmp/A Song.mp3") == 0 &&
              wcscmp(list->getFile(1), L"/tmp/B Song.mp3") == 0 &&
              wcscmp(list->getFile(2), L"/tmp/C Song.mp3") == 0,
          "the songs that are put in the list are put in it in the order of their names");

    playback.setSortFilesByName(false);
  }

  /*
    The songs of the list are put in order, the same way the client of
    windows puts them in order.
  */
  {
    Playlist *list = playback.getPlaylist();
    list->clear();

    list->addFile(L"/tmp/B Song.mp3");
    list->addFile(L"/tmp/A Song.mp3");
    list->setInfo(0, L"B Song", 200);
    list->setInfo(1, L"A Song", 100);

    list->sort(PLAYLIST_SORT_TITLE, false);
    Check(wcscmp(list->getTitle(0), L"A Song") == 0,
          "the songs of the list are put in order by the name of them");

    list->sort(PLAYLIST_SORT_LENGTH, false);
    Check(list->getLength(0) == 100,
          "the songs of the list are put in order by the length of them");

    list->sort(PLAYLIST_SORT_FILE, false);
    Check(wcscmp(list->getFile(0), L"/tmp/A Song.mp3") == 0,
          "the songs of the list are put in order by the name of the file");

    list->sort(PLAYLIST_SORT_PATH, false);
    Check(wcscmp(list->getFile(0), L"/tmp/A Song.mp3") == 0,
          "the songs of the list are put in order by the way to them");

    /* the song that plays stays the one it was */
    list->setCurrent(1);
    list->sort(PLAYLIST_SORT_TITLE, false);
    Check(wcscmp(list->getFile(list->getCurrent()), L"/tmp/B Song.mp3") == 0,
          "the song that plays stays the one it was when the list is put in order");

    /*
      The songs of the list are put in order by the one who made them, by
      the album of them and by the rate that is given to them, the same
      way the client of windows does it.
    */
    list->clear();

    list->addFile(L"/tmp/one.mp3");
    list->addFile(L"/tmp/two.mp3");
    list->addFile(L"/tmp/three.mp3");

    list->setInfo(0, L"The Third Song", 100);
    list->setInfo(1, L"The First Song", 100);
    list->setInfo(2, L"The Second Song", 100);

    list->setNames(0, L"The One Who Made It", L"The Album Of It", 1);
    list->setNames(1, L"The One Who Made It", L"The Album Of It", 5);
    list->setNames(2, L"Another One", L"Another Album", 3);

    list->sort(PLAYLIST_SORT_ARTIST, false);
    Check(wcscmp(list->getTitle(0), L"The Second Song") == 0,
          "the songs of the list are put in order by the one who made them");
    Check(wcscmp(list->getTitle(1), L"The First Song") == 0,
          "the songs of the list are put in order by the one who made them and by the name of them");

    list->sort(PLAYLIST_SORT_ALBUM, false);
    Check(wcscmp(list->getTitle(0), L"The Second Song") == 0,
          "the songs of the list are put in order by the album of them");

    list->sort(PLAYLIST_SORT_RATING, false);
    Check(wcscmp(list->getTitle(0), L"The Third Song") == 0,
          "the songs of the list are put in order by the rate of them");
    Check(list->getRating(2) == 5,
          "the rate of a song of the list is kept with it");


    /*
      The letters of the names are compared as if they were in capital
      letters, and the numbers in the names are compared as numbers.
    */
    list->clear();
    list->addFile(L"/tmp/song 10.mp3");
    list->addFile(L"/tmp/song 9.mp3");
    list->setInfo(0, L"", 100);
    list->setInfo(1, L"", 100);

    list->sort(PLAYLIST_SORT_FILE, false);
    Check(wcscmp(list->getFile(0), L"/tmp/song 9.mp3") == 0,
          "the numbers in the names of the files are compared as numbers");

    list->clear();
    list->addFile(L"/tmp/b Song.mp3");
    list->addFile(L"/tmp/A Song.mp3");
    list->setInfo(0, L"", 100);
    list->setInfo(1, L"", 100);

    list->sort(PLAYLIST_SORT_FILE, false);
    Check(wcscmp(list->getFile(0), L"/tmp/A Song.mp3") == 0,
          "the letters of the names of the files do not tell their order by their size");
  }

  /*
    The songs that are chosen are moved up or down in the list, and the
    songs that are in the list more than once are taken out of it, the
    same way the client of windows does it.
  */
  {
    Playlist *list = playback.getPlaylist();
    list->clear();

    list->addFile(L"/tmp/one.mp3");
    list->addFile(L"/tmp/two.mp3");
    list->addFile(L"/tmp/three.mp3");
    list->addFile(L"/tmp/four.mp3");

    /* the third song is chosen, and it goes up */
    list->select(2, false);
    list->moveSelected(-1);
    Check(wcscmp(list->getFile(1), L"/tmp/three.mp3") == 0,
          "the song that is chosen is moved up in the list");
    Check(wcscmp(list->getFile(2), L"/tmp/two.mp3") == 0,
          "the songs that are not chosen stay in their place");

    /* it goes down again, and it swaps with the song below it */
    list->moveSelected(1);
    Check(wcscmp(list->getFile(2), L"/tmp/three.mp3") == 0,
          "the song that is chosen is moved down in the list");
    Check(wcscmp(list->getFile(3), L"/tmp/four.mp3") == 0,
          "the song that is not chosen stays in its place");

    /* the songs that are chosen are moved together, and keep their order */
    list->select(1, false);
    list->select(2, true);
    list->moveSelected(-1);
    Check(wcscmp(list->getFile(0), L"/tmp/two.mp3") == 0,
          "the songs that are chosen are moved up in the list");
    Check(wcscmp(list->getFile(1), L"/tmp/three.mp3") == 0,
          "the songs that are chosen keep their order when they are moved");

    /* the song that plays stays the one it was */
    list->select(2, false);
    list->setCurrent(2);
    list->moveSelected(-1);
    Check(wcscmp(list->getFile(list->getCurrent()), L"/tmp/one.mp3") == 0,
          "the song that plays stays the one it was when the songs are moved");
    Check(list->getCurrent() == 1,
          "the place of the song that plays is changed when the song is moved");

    /* the songs that are in the list more than once are taken out of it */
    list->clear();
    list->addFile(L"/tmp/one.mp3");
    list->addFile(L"/tmp/two.mp3");
    list->addFile(L"/tmp/one.mp3");
    list->addFile(L"/tmp/three.mp3");

    Check(list->removeDuplicates() == 1,
          "the song that is in the list twice is taken out of it");
    Check(list->getCount() == 3,
          "the songs that are in the list once stay in it");
    Check(wcscmp(list->getFile(2), L"/tmp/three.mp3") == 0,
          "the songs of the list stay in their order when the ones that are twice are taken out");
  }

  /*
    The songs play in a random order, the same way the client of windows
    plays them: every song of the list plays once before any of them
    plays again.
  */
  {
    Playlist *list = playback.getPlaylist();
    list->clear();

    for (int i = 0; i < 8; i++)
    {
      wchar_t name[64];
      swprintf(name, 64, L"/tmp/song %d.mp3", i);
      list->addFile(name);
    }

    /* the songs that play are all of them, and none of them twice */
    bool seen[8] = {false};
    int count = 0;

    for (int i = 0; i < 8; i++)
    {
      int at = list->getRandom(-1);
      if (at < 0 || at >= 8)
        break;

      if (seen[at])
        break;

      seen[at] = true;
      count++;
    }

    Check(count == 8,
          "every song of the list plays once before any of them plays again");

    /* the song that plays is not picked again */
    int again = list->getRandom(3);
    Check(again != 3,
          "the song that plays is not picked again when the songs play in a random order");
  }

  /*
    A song that cannot be played leaves an error in the player, and the
    error is shown in the window of it.
  */
  {
    const char *broken = "/tmp/winamp-playback-test-broken.txt";
    FILE *file = fopen(broken, "wb");
    if (file)
    {
      fwrite("this is not a song", 1, 18, file);
      fclose(file);

      wchar_t wideBroken[1024];
      at = 0;
      for (; broken[at] && at < sizeof(wideBroken) / sizeof(*wideBroken) - 1; at++)
        wideBroken[at] = (wchar_t)(unsigned char)broken[at];
      wideBroken[at] = 0;

      playback.getPlaylist()->clear();
      const wchar_t *brokenFiles[1] = { wideBroken };
      playback.addFiles(brokenFiles, 1);

      /* the song is played, and it cannot be played */
      playback.playFile(0);

      Check(!playback.isPlaying(), "the song that cannot be played does not play");
      Check(playback.getError() && playback.getError()[0],
            "the error of the song that cannot be played is in the player");
      Check(wcsstr(playback.getError(), L"winamp-playback-test-broken.txt") != nullptr,
            "the error of the song names the file of it");

      /* the error is gone when the player stops */
      playback.stop();
      Check(playback.getError() == nullptr || playback.getError()[0] == 0,
            "the error of the song is gone when the player stops");
    }
    else
    {
      Check(false, "the file of the song that cannot be played can be made");
    }
  }

  /* a song with letters that are not of the latin alphabet in the name of
     it plays as well */
  {
    const char *path = "/tmp/winamp-playback-test-\xc3\xa4\xc3\xb6\xc3\xbc.wav";
    if (!WriteWave(path, 500, 44100))
    {
      Check(false, "the song with letters in the name of it can be made");
    }
    else
    {
      Playback other;
      other.setPluginDirectory(widePlugins);

      std::wstring wide = WideFromUtf8(path);
      const wchar_t *files[1] = { wide.c_str() };
      other.addFiles(files, 1);
      other.playFile(0);

      Check(other.isPlaying(), "the song with letters in the name of it plays");

      /* the song is opened in the thread of the sound, so the test waits for it */
      for (int i = 0; i < 300 && other.getLength() <= 0; i++)
        usleep(10000);

      Check(other.getLength() > 400 && other.getLength() < 600,
            "the length of the song with letters in the name of it is about half a second");

      wchar_t name[512];
      Check(other.getSongName(name, 512), "the song with letters in the name of it has a name");
      Check(wcscmp(name, L"winamp-playback-test-\u00E4\u00F6\u00FC") == 0,
            "the name of the song with letters in the name of it is the name of the file");

      other.stop();
      unlink(path);
    }
  }

  printf("%s\n", g_failures ? "FAIL" : "OK");
  return g_failures ? 1 : 0;
}
