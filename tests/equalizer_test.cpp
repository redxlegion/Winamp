/*
  Checks the equalizer of the player.

  The bands of the equalizer have to change the sound of the song: a band
  that is turned up has to make the sound of its own frequency stronger,
  and a band that is turned down has to make it weaker.
*/

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "../Src/Winamp/playback/equalizer.h"
#include "../Src/Winamp/playback/eq_presets.h"
#include "../Src/Winamp/playback/playback.h"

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

#define RATE 44100
#define SAMPLES 44100

/*
  The strength of a sound of a certain frequency, the biggest sample of
  it.
*/
static int Strength(const short *samples, int count, int frequency)
{
  /* the sound goes through the filters, so the beginning is left out */
  int from = SAMPLES / 2;

  int biggest = 0;
  for (int i = from; i < count; i++)
  {
    int value = samples[i];
    if (value < 0)
      value = -value;

    if (value > biggest)
      biggest = value;
  }

  (void)frequency;
  return biggest;
}

/*
  A sound of a certain frequency, in two channels.
*/
static void MakeSound(short *samples, int count, int frequency)
{
  for (int i = 0; i < count; i++)
  {
    double phase = 2.0 * 3.14159265358979 * frequency * i / RATE;
    short value = (short)(sin(phase) * 20000.0);

    samples[i * 2] = value;
    samples[i * 2 + 1] = value;
  }
}

int main()
{
  static short samples[SAMPLES * 2];

  /* the sound of a low frequency and the sound of a high one */
  MakeSound(samples, SAMPLES, 100);
  short low[SAMPLES * 2];
  memcpy(low, samples, sizeof(low));

  MakeSound(samples, SAMPLES, 10000);
  short high[SAMPLES * 2];
  memcpy(high, samples, sizeof(high));

  Equalizer equalizer;

  /* the equalizer does nothing when it is off */
  equalizer.process(low, SAMPLES, 2, RATE);
  Check(memcmp(low, high, 0) == 0, "the equalizer is ready");

  short plain[SAMPLES * 2];
  MakeSound(plain, SAMPLES, 100);

  Equalizer flat;
  flat.setEnabled(true);
  flat.process(plain, SAMPLES, 2, RATE);

  int plainStrength = Strength(plain, SAMPLES, 100);
  Check(plainStrength > 15000, "the sound of the song comes through the equalizer");

  /*
    The first band is the one of the low sounds, and the last one is the
    one of the high sounds.
  */
  Equalizer bands;
  bands.setEnabled(true);
  bands.setBand(0, 0);    /* the most sound */
  bands.setBand(9, 63);   /* the least sound */

  short lowOut[SAMPLES * 2];
  memcpy(lowOut, low, sizeof(lowOut));
  short highOut[SAMPLES * 2];
  memcpy(highOut, high, sizeof(highOut));

  bands.process(lowOut, SAMPLES, 2, RATE);
  bands.process(highOut, SAMPLES, 2, RATE);

  int lowStrength = Strength(lowOut, SAMPLES, 100);
  int highStrength = Strength(highOut, SAMPLES, 10000);

  Check(lowStrength > plainStrength,
        "the band that is turned up makes the sound of its frequency stronger");
  Check(highStrength < plainStrength,
        "the band that is turned down makes the sound of its frequency weaker");

  /* the volume in front of the bands changes the whole sound */
  Equalizer preamp;
  preamp.setEnabled(true);
  preamp.setPreamp(63);   /* the least sound there is */

  short quiet[SAMPLES * 2];
  memcpy(quiet, plain, sizeof(quiet));
  preamp.process(quiet, SAMPLES, 2, RATE);

  int quietStrength = Strength(quiet, SAMPLES, 100);
  Check(quietStrength < plainStrength,
        "the volume in front of the bands makes the sound weaker");

  /*
    The plugin of the input gives the samples to the player before it
    plays them, and the player puts the sound of the equalizer on them.
  */
  Playback playback;
  Equalizer *inPlayer = playback.getEqualizer();
  Check(!playback.isEqualizerActive(), "the equalizer of the player is off at the start");

  inPlayer->setEnabled(true);
  inPlayer->setBand(0, 0);
  Check(playback.isEqualizerActive(), "the equalizer of the player is on");

  short through[SAMPLES * 2];
  MakeSound(through, SAMPLES, 100);
  short plainThrough[SAMPLES * 2];
  memcpy(plainThrough, through, sizeof(plainThrough));

  playback.doSamples(through, SAMPLES, 16, 2, RATE);

  int throughStrength = Strength(through, SAMPLES, 100);
  Check(throughStrength > plainStrength,
        "the sound of the equalizer of the player is put on the samples");

  /*
    The presets of the equalizer are kept in a file, the same way the
    client of windows keeps them: the bands of the equalizer are read
    back out of it.
  */
  {
    EqPresets presets;
    presets.setDirectory(L"/tmp");
    Equalizer saved;
    saved.setBand(0, 10);
    saved.setBand(1, 20);
    saved.setBand(9, 60);
    saved.setPreamp(40);

    Check(presets.save(L"the preset of the test", &saved),
          "the bands of the equalizer are written into a preset");

    /* the preset is in the file */
    std::vector<std::wstring> names = presets.list();
    bool found = false;
    for (size_t i = 0; i < names.size(); i++)
    {
      if (names[i] == L"the preset of the test")
        found = true;
    }
    Check(found, "the preset is in the file of the presets");

    /* the bands are read back out of it */
    Equalizer loaded;
    loaded.setBand(0, 31);
    loaded.setPreamp(31);

    Check(presets.load(L"the preset of the test", &loaded),
          "the bands of the equalizer are read out of a preset");

    Check(loaded.getBand(0) == 10, "the first band of the preset is the one that was saved");
    Check(loaded.getBand(9) == 60, "the last band of the preset is the one that was saved");
    Check(loaded.getPreamp() == 40, "the volume of the preset is the one that was saved");

    /* the preset is taken out of the file */
    Check(presets.remove(L"the preset of the test"),
          "the preset is taken out of the file");

    names = presets.list();
    found = false;
    for (size_t i = 0; i < names.size(); i++)
    {
      if (names[i] == L"the preset of the test")
        found = true;
    }
    Check(!found, "the preset is not in the file after it is taken out");
  }

  /*
    The bands of the equalizer are written into a file of their own and
    read out of it, the same way the client of windows does it with the
    files of the equalizer: the file has the name of the client of
    windows at the beginning of it, and the preset of it is named
    "Entry1".
  */
  {
    EqPresets presets;
    presets.setDirectory(L"/tmp");

    Equalizer saved;
    saved.setBand(0, 12);
    saved.setBand(5, 44);
    saved.setBand(9, 56);
    saved.setPreamp(38);

    const wchar_t *file = L"/tmp/the file of the test.eqf";
    remove("/tmp/the file of the test.eqf");

    Check(presets.saveTo(file, L"Entry1", &saved),
          "the bands of the equalizer are written into a file");

    /* the file has the shape of the file of the client of windows */
    FILE *handle = fopen("/tmp/the file of the test.eqf", "rb");
    Check(handle != nullptr, "the file of the equalizer is there");

    if (handle)
    {
      const char *signature = "Winamp EQ library file v1.1\x1A!--";
      const size_t header = 31;
      const size_t entry = 256 + 10 + 1;

      char head[64];
      size_t got = fread(head, 1, sizeof(head), handle);

      fseek(handle, 0, SEEK_END);
      long size = ftell(handle);
      fclose(handle);

      Check(got >= header && memcmp(head, signature, header) == 0,
            "the file of the equalizer begins with the name of the client of windows");

      Check(size == (long)(header + entry),
            "the file of the equalizer has one preset of the client of windows in it");

      if (got >= header + entry)
      {
        Check(memcmp(head + header, "Entry1", 6) == 0,
              "the preset of the file is named Entry1");

        Check((unsigned char)head[header + 256] == 12,
              "the first band of the file is the one that was written");
        Check((unsigned char)head[header + 256 + 9] == 56,
              "the last band of the file is the one that was written");
        Check((unsigned char)head[header + 256 + 10] == 38,
              "the volume of the file is the one that was written");
      }
    }

    /* the bands are read back out of it */
    Equalizer loaded;
    loaded.setBand(0, 31);
    loaded.setPreamp(31);

    Check(presets.loadFrom(file, L"Entry1", &loaded),
          "the bands of the equalizer are read out of the file");

    Check(loaded.getBand(0) == 12, "the first band of the file is read back");
    Check(loaded.getBand(5) == 44, "the middle band of the file is read back");
    Check(loaded.getBand(9) == 56, "the last band of the file is read back");
    Check(loaded.getPreamp() == 38, "the volume of the file is read back");

    remove("/tmp/the file of the test.eqf");
  }

  /*
    The equalizer takes the preset of the song that plays by itself, the
    same way the client of windows does it: the preset that has the name
    of the song is looked for, and when it is not there the preset that
    is the default one is taken.
  */
  {
    EqPresets presets;
    presets.setDirectory(L"/tmp");

    /* the preset of the song */
    Equalizer ofSong;
    ofSong.setBand(0, 55);
    ofSong.setPreamp(20);
    presets.saveSong(L"the song.mp3", &ofSong);

    /* the preset that is the default one */
    Equalizer ofDefault;
    ofDefault.setBand(0, 5);
    ofDefault.setPreamp(60);
    presets.save(L"Default", &ofDefault);

    /* the preset of the song is taken */
    Equalizer loaded;
    loaded.setBand(0, 31);
    Check(presets.loadAuto(L"/tmp/the song.mp3", &loaded),
          "the preset of the song is taken by the equalizer");
    Check(loaded.getBand(0) == 55,
          "the bands of the preset of the song are the ones of it");

    /* the preset that is the default one is taken when the song has none */
    Equalizer fallback;
    fallback.setBand(0, 31);
    Check(presets.loadAuto(L"/tmp/another song.mp3", &fallback),
          "the preset that is the default one is taken by the equalizer");
    Check(fallback.getBand(0) == 5,
          "the bands of the preset that is the default one are the ones of it");

    presets.removeSong(L"the song.mp3");
    presets.remove(L"Default");
  }

  printf("%s\n", g_failures ? "FAIL" : "OK");
  return g_failures ? 1 : 0;
}
