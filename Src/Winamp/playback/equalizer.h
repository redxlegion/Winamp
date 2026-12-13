/*
  The equalizer of the player.

  The equalizer holds the ten bands of the player, the volume in front of
  them and the switch that says whether they are used.  The sound of the
  bands is made by the library of the client of windows.
*/

#ifndef NULLSOFT_WINAMP_EQUALIZER_H
#define NULLSOFT_WINAMP_EQUALIZER_H

/* the number of the bands of the equalizer */
#define EQUALIZER_BANDS 10

/* the value of a band that does not change the sound */
#define EQUALIZER_MIDDLE 31

/* the number of the samples that are worked on at once */
#define EQUALIZER_BUFFER 8192

class Equalizer
{
public:
  Equalizer();

  /* the bands of the equalizer, from 0 to 64 */
  int getBand(int index) const;
  void setBand(int index, int value);

  /* the volume in front of the bands, from 0 to 64 */
  int getPreamp() const { return preamp; }
  void setPreamp(int value);

  /* whether the bands are used */
  bool isEnabled() const { return enabled; }
  void setEnabled(bool value);

  /* whether the settings of the song are used */
  bool isAuto() const { return automatic; }
  void setAuto(bool value);

  /* all the bands go back to the middle */
  void reset();

  /* the sound of the bands */
  void setup(int rate);
  void process(short *samples, int count, int channels, int rate);

private:
  /* the value of the bands goes into the filters of the library */
  void updateGains();

  int bands[EQUALIZER_BANDS];
  int preamp;
  bool enabled;
  bool automatic;

  /* the state of the filters, one for every channel */
  void *filters[2];
  int filterChannels;
  int filterRate;

  /* the samples that are worked on, so that they are not made every time */
  float bufferIn[EQUALIZER_BUFFER];
  float bufferOut[EQUALIZER_BUFFER];
};

#endif
