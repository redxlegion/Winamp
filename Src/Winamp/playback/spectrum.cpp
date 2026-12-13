/*
  The spectrum analyser of the player.

  The sound that is played is taken apart into bands of frequencies, and
  the height of every band is shown in the place of the visualiser of
  the window of the player.
*/

#include "spectrum.h"

#include <math.h>
#include <string.h>

Spectrum::Spectrum()
    : ringEnd(0)
{
  memset(values, 0, sizeof(values));
  memset(ring, 0, sizeof(ring));
  memset(magnitude, 0, sizeof(magnitude));

  /* the window that is put on the samples before they are taken apart */
  for (int i = 0; i < SPECTRUM_SAMPLES; i++)
    window[i] = (float)(0.5 * (1.0 - cos(2.0 * 3.14159265358979 * i / (SPECTRUM_SAMPLES - 1))));

  /* the table of the twiddles of the transform */
  for (int i = 0; i < SPECTRUM_SAMPLES; i++)
  {
    double angle = -2.0 * 3.14159265358979 * i / SPECTRUM_SAMPLES;

    cosTable[i] = (float)cos(angle);
    sinTable[i] = (float)sin(angle);
  }
}

/*
  The sound in the middle of the parts of the sound that are next to it,
  the same way the client of windows puts the parts of the sound at the
  ends of a band between their neighbours.
*/
static float hermite(float x, float y0, float y1, float y2, float y3)
{
  float c0 = y1;
  float c1 = 0.5f * (y2 - y0);
  float c3 = 1.5f * (y1 - y2) + 0.5f * (y3 - y0);
  float c2 = y0 - y1 + c1 - c3;

  return ((c3 * x + c2) * x + c1) * x + c0;
}

/*
  The transform itself: the samples are put in the two halves of the
  table, and they are taken apart from the biggest to the smallest.
*/
static void transform(float *real, float *imaginary,
                      const float *cosTable, const float *sinTable)
{
  /* the bits of the order of the samples are turned over */
  for (int i = 1, j = 0; i < SPECTRUM_SAMPLES; i++)
  {
    int bit = SPECTRUM_SAMPLES >> 1;

    for (; j & bit; bit >>= 1)
      j ^= bit;

    j ^= bit;

    if (i < j)
    {
      float at = real[i];
      real[i] = real[j];
      real[j] = at;

      at = imaginary[i];
      imaginary[i] = imaginary[j];
      imaginary[j] = at;
    }
  }

  for (int size = 2; size <= SPECTRUM_SAMPLES; size *= 2)
  {
    int half = size / 2;
    int step = SPECTRUM_SAMPLES / size;

    for (int i = 0; i < SPECTRUM_SAMPLES; i += size)
    {
      for (int j = 0; j < half; j++)
      {
        int even = i + j;
        int odd = even + half;

        float c = cosTable[j * step];
        float s = sinTable[j * step];

        float re = real[odd] * c - imaginary[odd] * s;
        float im = real[odd] * s + imaginary[odd] * c;

        real[odd] = real[even] - re;
        imaginary[odd] = imaginary[even] - im;
        real[even] += re;
        imaginary[even] += im;
      }
    }
  }
}

/*
  The sound is put aside in a ring, the same way the client of windows
  keeps it while the sound is played.  This is done in the thread of the
  sound, so it does nothing but copy the samples.
*/
void Spectrum::process(const short *samples, int count, int channels, int rate)
{
  if (!samples || count <= 0 || channels <= 0)
    return;

  unsigned int end = ringEnd.load(std::memory_order_relaxed);

  for (int i = 0; i < count; i++)
  {
    /*
      The sound of the channels is put together, the same way the client
      of windows puts it together: the channels are added, and the size
      of the sound is divided by the number of them at the end.  A sound
      that has one channel only is put in twice, the same way the client
      of windows puts it in twice.
    */
    float value = 0.0f;
    for (int c = 0; c < channels; c++)
      value += (float)samples[i * channels + c];

    if (channels == 1)
      value *= 2.0f;

    value *= 1.0f / 32768.0f;

    ring[end & (SPECTRUM_RING - 1)] = value;
    end++;
  }

  ringEnd.store(end, std::memory_order_relaxed);
}

/*
  The sound of the last moment is taken apart, and the bands are spread
  out over the whole of it, the same way the client of windows spreads
  them out: the bands are in the scale of the notes of the music, and
  the size of one of them is the sound between its two ends.
*/
void Spectrum::update()
{
  /* the last samples of the sound */
  unsigned int end = ringEnd.load(std::memory_order_relaxed);

  for (int i = 0; i < SPECTRUM_SAMPLES; i++)
  {
    unsigned int at = (end - SPECTRUM_SAMPLES + i) & (SPECTRUM_RING - 1);

    real[i] = ring[at] * window[i];
    imaginary[i] = 0.0f;
  }

  /*
    The shape of the sound is taken out of the samples of the last
    moment, the same way the client of windows takes it for the
    oscilloscope: the samples are put in the scale of the one of the
    client, where the sound of the whole is 32.
  */
  {
    const int points = SPECTRUM_BANDS;
    const int samples = SPECTRUM_SAMPLES;

    for (int x = 0; x < points; x++)
    {
      /* the sample of the sound that is at this place of the shape */
      int at = (int)((float)x * (float)samples / (float)points);

      unsigned int index = (end - samples + at) & (SPECTRUM_RING - 1);

      wave[x] = (int)lrintf(ring[index] * 32.0f);
    }
  }

  transform(real, imaginary, cosTable, sinTable);

  /*
    The size of every band of the transform.  The sound is put in the
    scale of the client of windows, the same way it puts it there: the
    sound of the whole of it is half of the size of it.
  */
  for (int i = 0; i < SPECTRUM_SAMPLES / 2; i++)
  {
    float re = real[i];
    float im = imaginary[i];

    magnitude[i] = sqrt(re * re + im * im) * 0.5f;
  }

  /*
    The ends of the bands are in the scale of the notes of the music,
    the same way the client of windows has them: the band of the top of
    the sound is at the note that is twelve times the band of the bottom.
  */
  float bla = 255.0f / (float)pow(2.0, (double)SPECTRUM_BANDS / 12.0);

  float next = ((float)pow(2.0, 0.0 / 12.0) - 1.0f) * bla + 1.0f;

  for (int x = 0; x < SPECTRUM_BANDS; x++)
  {
    float binF = next;
    next = ((float)pow(2.0, (double)(x + 1) / 12.0) - 1.0f) * bla + 1.0f;

    /*
      The sound of the band is the sound that is in it, the same way the
      client of windows takes it: the parts of the sound at the ends of
      the band are put between the parts that are next to them, and the
      band takes the sound of all of them together.
    */
    float thisValue = 0.0f;

    int bin = (int)lrintf(floorf(binF));
    int end = (int)lrintf(floorf(next));
    if (end > SPECTRUM_SAMPLES / 2 - 1)
      end = SPECTRUM_SAMPLES / 2 - 1;

    /* the share of the first part of the sound that is in the band */
    float mult = ((float)(bin + 1)) - binF;
    bool herm = true;

    do
    {
      if (bin == end)
      {
        /* the share of the last part of the sound that is in the band */
        mult = next - binF;
        herm = true;
      }

      if (herm)
      {
        float c = 0.0f, d = 0.0f;
        if (bin < SPECTRUM_SAMPLES / 2 - 1)
          c = magnitude[bin + 1];
        if (bin < SPECTRUM_SAMPLES / 2 - 2)
          d = magnitude[bin + 2];

        thisValue += hermite(binF - (float)bin,
                             magnitude[bin - 1], magnitude[bin], c, d) * mult;
      }
      else
      {
        thisValue += magnitude[bin];
      }

      herm = false;
      bin++;
      binF = (float)bin;
    }
    while (bin <= end);

    /* the sound of the band is put in the scale of the bars */
    int value = (int)lrintf(thisValue > 255.0f ? 255.0f : thisValue);
    if (value < 0) value = 0;

    values[x] = value;
  }
}

/*
  The sound of the last moment is written into the buffer, in the scale
  of the plugins of the visualiser of the client of windows: the sound
  of the whole of it is 128, and the sound of it is around it.
*/
void Spectrum::copyWaveform(unsigned char *out, int count) const
{
  if (!out || count <= 0)
    return;

  unsigned int end = ringEnd.load(std::memory_order_relaxed);

  for (int i = 0; i < count; i++)
  {
    /*
      The sound of the last moment is taken out of the ring of it.  The
      ring is shorter than the number of the values that are wanted, so
      the sound of it is put in the buffer as many times as it is needed.
    */
    unsigned int index = (end - (unsigned int)count + (unsigned int)i) & (SPECTRUM_RING - 1);

    float value = ring[index] * 127.0f;
    if (value > 127.0f) value = 127.0f;
    if (value < -128.0f) value = -128.0f;

    out[i] = (unsigned char)((int)lrintf(value) + 128);
  }
}
