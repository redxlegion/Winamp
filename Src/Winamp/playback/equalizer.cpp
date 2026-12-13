/*
  The equalizer of the player.

  The equalizer holds the ten bands of the player, the volume in front of
  them and the switch that says whether they are used.  The sound of the
  bands is made by the library of the client of windows.
*/

#include "equalizer.h"

#include "eq10dsp.h"

#include <math.h>
#include <stdlib.h>
#include <string.h>

/*
  The value of a band of the equalizer, which goes from 0 to 64, is turned
  into the number of decibels of the sound.  The middle of the band does
  not change the sound, and the value 0 is the most sound there is.

  This is the same turn around the client of windows does.
*/
static double BandToDecibels(int value)
{
  double v = (double)(value - EQUALIZER_MIDDLE);
  if (v < -31.0) v = -31.0;
  if (v > 32.0) v = 32.0;

  if (v > 0.0)
    return -12.0 * (v / 32.0);
  if (v < 0.0)
    return -12.0 * (v / 31.0);

  return 0.0;
}

Equalizer::Equalizer()
  : preamp(EQUALIZER_MIDDLE),
    enabled(false),
    automatic(false),
    filterChannels(0),
    filterRate(0)
{
  for (int i = 0; i < EQUALIZER_BANDS; i++)
    bands[i] = EQUALIZER_MIDDLE;

  for (int i = 0; i < 2; i++)
    filters[i] = NULL;
}

int Equalizer::getBand(int index) const
{
  if (index < 0 || index >= EQUALIZER_BANDS)
    return EQUALIZER_MIDDLE;

  return bands[index];
}

void Equalizer::setBand(int index, int value)
{
  if (index < 0 || index >= EQUALIZER_BANDS)
    return;

  if (value < 0) value = 0;
  if (value > 64) value = 64;

  bands[index] = value;

  /* the filters of the library get the new value of the band */
  updateGains();
}

void Equalizer::setPreamp(int value)
{
  if (value < 0) value = 0;
  if (value > 64) value = 64;

  preamp = value;
}

void Equalizer::setEnabled(bool value)
{
  enabled = value;
}

void Equalizer::setAuto(bool value)
{
  automatic = value;
}

void Equalizer::reset()
{
  for (int i = 0; i < EQUALIZER_BANDS; i++)
    bands[i] = EQUALIZER_MIDDLE;
}

/*
  The filters of the library are made for a certain sample rate, so they
  are made again when the rate changes.
*/
void Equalizer::setup(int rate)
{
  if (rate == filterRate && filterChannels > 0)
    return;

  for (int i = 0; i < 2; i++)
  {
    if (filters[i])
    {
      free(filters[i]);
      filters[i] = NULL;
    }
  }

  filterChannels = 2;
  filterRate = rate;

  for (int i = 0; i < 2; i++)
  {
    eq10_t *eq = (eq10_t *)calloc(1, sizeof(eq10_t));
    if (!eq)
      continue;

    eq10_setup(eq, 1, rate);
    filters[i] = eq;
  }

  /* the bands go into the filters */
  updateGains();
}

/*
  The value of the bands goes into the filters of the library.  The value
  of a band that does not change the sound is the middle one.
*/
void Equalizer::updateGains()
{
  for (int i = 0; i < EQUALIZER_BANDS; i++)
  {
    double gain = BandToDecibels(bands[i]);

    for (int c = 0; c < 2; c++)
    {
      if (filters[c])
        eq10_setgain((eq10_t *)filters[c], 1, i, gain);
    }
  }
}

/*
  The sound of the bands is put on the samples of the song.  The samples
  are the ones of the player, in the order of the channels.
*/
void Equalizer::process(short *samples, int count, int channels, int rate)
{
  if (!enabled || !samples || count <= 0)
    return;

  if (channels < 1 || channels > 2)
    return;

  setup(rate);

  /* the volume in front of the bands is a gain of the whole sound */
  float gain = (float)pow(10.0, BandToDecibels(preamp) / 20.0);

  /*
    The filters of the library only write the sound when a band changes
    it, so the sound goes through as it is when all the bands are in the
    middle.
  */
  bool changed = false;
  for (int i = 0; i < EQUALIZER_BANDS; i++)
  {
    if (BandToDecibels(bands[i]) != 0.0)
      changed = true;
  }

  /*
    The samples are worked on in pieces, so that the filters of the
    library stay inside of the buffers however many samples there are.
  */
  int piece = (int)(sizeof(bufferIn) / sizeof(bufferIn[0])) / channels;
  if (piece < 1)
    piece = 1;

  for (int from = 0; from < count; from += piece)
  {
    int inPiece = count - from;
    if (inPiece > piece)
      inPiece = piece;

    int total = inPiece * channels;
    short *here = samples + from * channels;

    if (!changed)
    {
      for (int i = 0; i < total; i++)
      {
        float value = here[i] * gain;

        if (value > 32767.0f) value = 32767.0f;
        if (value < -32768.0f) value = -32768.0f;

        here[i] = (short)value;
      }

      continue;
    }

    for (int i = 0; i < total; i++)
      bufferIn[i] = here[i] / 32768.0f;

    memset(bufferOut, 0, sizeof(bufferOut));

    for (int c = 0; c < channels && c < 2; c++)
    {
      if (!filters[c])
        continue;

      eq10_processf((eq10_t *)filters[c], bufferIn, bufferOut, inPiece, c, channels);
    }

    for (int i = 0; i < total; i++)
    {
      float value = bufferOut[i] * gain;

      if (value > 1.0f) value = 1.0f;
      if (value < -1.0f) value = -1.0f;

      here[i] = (short)(value * 32767.0f);
    }
  }
}
