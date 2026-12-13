/*
  The presets of the equalizer.

  The client of windows keeps the presets of the equalizer in a file of
  its own, the same way it does: the file holds the name of every preset
  and the bands of the equalizer with them.  The file of this port has the
  same shape as the one of the client, so the presets can be moved from
  one to the other.
*/

#ifndef NULLSOFT_WINAMP_EQ_PRESETS_H
#define NULLSOFT_WINAMP_EQ_PRESETS_H

#include <string>
#include <vector>

class Equalizer;

/*
  The presets of the equalizer of the player.  The presets are kept in
  the file of the client of windows, which is in the directory of the
  settings of the player.
*/
class EqPresets
{
public:
  EqPresets();

  /* the directory the file of the presets is in */
  void setDirectory(const wchar_t *directory);

  /* the file of the presets, the one of the client of windows */
  const wchar_t *getPath() const { return path.c_str(); }

  /* the names of the presets that are in the file */
  std::vector<std::wstring> list();

  /* the bands of the equalizer are read out of a preset */
  bool load(const wchar_t *name, Equalizer *equalizer);

  /*
    The bands of the equalizer are read out of the preset of the song
    that plays, the same way the client of windows reads them: the preset
    that has the name of the song is looked for, and when it is not there
    the preset that is the default one is taken.
  */
  bool loadAuto(const wchar_t *song, Equalizer *equalizer);

  /* the bands of the equalizer are written into a preset */
  bool save(const wchar_t *name, Equalizer *equalizer);

  /*
    The bands of the equalizer are written into a preset of a song.  The
    presets of the songs are kept in a file of their own, the same way
    the client of windows keeps them.
  */
  bool saveSong(const wchar_t *name, Equalizer *equalizer);

  /* a preset is taken out of the file */
  bool remove(const wchar_t *name);

  /* a preset of a song is taken out of the file of the songs */
  bool removeSong(const wchar_t *name);

private:
  /* the file of the presets */
  std::wstring path;

  /* the file of the presets that are taken for the songs */
  std::wstring songPath;

  /* the directory of the settings of the player */
  std::wstring directory;

  /* the bands of the equalizer are read out of a file of presets */
public:
  bool loadFrom(const std::wstring &file, const wchar_t *name, Equalizer *equalizer);

  /* the bands of the equalizer are written into a file of presets */
  bool saveTo(const std::wstring &file, const wchar_t *name, Equalizer *equalizer);

private:

  /* a preset is taken out of a file of presets */
  bool removeFrom(const std::wstring &file, const wchar_t *name);
};

#endif
