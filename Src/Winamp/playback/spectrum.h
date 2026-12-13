/*
  The spectrum analyser of the player.

  The sound that is played is taken apart into bands of frequencies, and
  the height of every band is shown in the place of the visualiser of
  the window of the player.

  The sound is put aside by the thread of the sound, and it is taken
  apart by the thread that draws the window, the same way the client of
  windows does it: the sound of the last moment is taken apart with a
  fast transform, and the bands are spread out over the whole of it.
*/

#ifndef _SPECTRUM_H
#define _SPECTRUM_H

#include <atomic>

/*
  The number of the bands of the spectrum.

  The analyser of the client of windows draws a bar for every band in
  the place of the visualiser, and that place is 76 pixels wide, so the
  bands are 75, the same way the client of windows has them.
*/
#define SPECTRUM_BANDS 75

/* the number of the samples that are taken apart at once */
#define SPECTRUM_SAMPLES 512

/* the number of the samples that are kept while the sound is played */
#define SPECTRUM_RING 2048

class Spectrum
{
public:
  Spectrum();

  /*
    The samples of the sound are put in the spectrum.  The count is the
    number of the samples of one channel, the same way the player gives
    them to the equalizer.  This happens in the thread of the sound, so
    it does nothing but keep the samples.
  */
  void process(const short *samples, int count, int channels, int rate);

  /*
    The bands are worked out again out of the sound of the last moment.
    This happens in the thread that draws the window, the same way the
    client of windows does it in the thread of the analyser.
  */
  void update();

  /* the height of the bands, from 0 to 255 */
  const int *bands() const { return values; }

  /*
    The shape of the sound of the last moment, the same way the client
    of windows takes it for the oscilloscope: the size of it is in the
    same scale as the one of the client, from -32 to 32.
  */
  const int *waveform() const { return wave; }

  /*
    The sound of the last moment is written into the buffer, in the
    scale of the plugins of the visualiser of the client of windows: the
    sound of the whole of it is 128, and the sound of it is around it.
  */
  void copyWaveform(unsigned char *out, int count) const;

private:
  /* the bands of the spectrum */
  int values[SPECTRUM_BANDS];

  /* the shape of the sound, for the oscilloscope */
  int wave[SPECTRUM_BANDS];

  /* the sound that is played, in a ring */
  float ring[SPECTRUM_RING];
  std::atomic<unsigned int> ringEnd;

  /* the samples that are taken apart, and the table of the twiddles */
  float window[SPECTRUM_SAMPLES];
  float real[SPECTRUM_SAMPLES];
  float imaginary[SPECTRUM_SAMPLES];
  float cosTable[SPECTRUM_SAMPLES];
  float sinTable[SPECTRUM_SAMPLES];

  /* the size of every band of the transform */
  float magnitude[SPECTRUM_SAMPLES / 2];
};

#endif
