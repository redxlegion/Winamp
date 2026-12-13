/*
  The names of the songs.

  The names of a song come out of the file of it, the same way the client
  of windows reads them: the name of the song, the one who made it, the
  album it is in, the year it came out and the rate that is given to it
  are read out of the tags of the file.
*/

#ifndef NULLSOFT_WINAMP_TAG_H
#define NULLSOFT_WINAMP_TAG_H

#include <wchar.h>

#include <string>

/*
  The names of a song, as they are written in the tags of the file of
  it.
*/
struct SongTag
{
  /* the name of the song */
  std::string title;

  /* the one who made the song */
  std::string artist;

  /* the album the song is in */
  std::string album;

  /* the year the song came out */
  std::string year;

  /* the kind of the song */
  std::string genre;

  /* the remark of the song */
  std::string comment;

  /* the one who made the album of the song */
  std::string albumArtist;

  /* the one who wrote the song */
  std::string composer;

  /* the one who put the song out */
  std::string publisher;

  /*
    The gain of the song and of the album of it, in the way that the
    replay gain says.  They are empty when the song has none of them.
  */
  std::string replayGainTrack;
  std::string replayGainAlbum;

  /*
    The number of the song in the album of it, the number of the disc it
    is on and the beats of a minute of it.  They are 0 when the song has
    none of them.
  */
  int track;
  int disc;
  int bpm;

  /* the rate that is given to the song, from 0 to 5, and -1 when the
     song has none */
  int rating;

  /* the song has a picture of its own */
  bool hasPicture;

  SongTag() : track(0), disc(0), bpm(0), rating(-1), hasPicture(false) { }
};

/*
  The names of a song are read out of the file of it.  The tags of the
  files of the second and of the first version are read, the same way the
  client of windows reads them.
*/
bool TagRead(const wchar_t *file, SongTag *tag);

/*
  The rate that is given to a song is written into the file of it, the
  same way the client of windows writes it.
*/
bool TagWriteRating(const wchar_t *file, int rating);

/*
  The picture of the album of the song is read out of the file of it, the
  same way the client of windows reads it out of the file of the song.
  The bytes of the picture are put into the data and the kind of it (the
  kind of the picture, like "image/jpeg") into the kind.
*/
bool TagReadPicture(const wchar_t *file, std::string *data, std::string *kind);

/*
  The names of a song are written into the file of it, the same way the
  client of windows writes them.  The names that are not in the file are
  written into it, and the ones that are in it are written over.
*/
bool TagWrite(const wchar_t *file, const SongTag *tag);

/*
  The picture of the album of a song is written into the file of it.
  The picture that is in the file is written over.  The data is the
  bytes of the picture and the kind is the kind of it, like
  "image/jpeg".  The picture that is in the file is taken out when the
  data is nothing.
*/
bool TagWritePicture(const wchar_t *file, const char *data, size_t length,
                     const char *kind);

/*
  The names of a song are made out of the name of its file, the same way
  the client of windows does it when it tags a song by itself: the number
  of the song in the album of it, the one who made it and the name of it.
  The name of the file is the name of it without the directory of it and
  without the ending of it.
*/
bool NamesFromFileName(const std::string &name, SongTag *tag);

/*
  The name of a song is made out of the names of it, in the way that the
  format says: the names of the tags are put in the place of the words of
  the format, the same way the client of windows does it.  The words of
  the format are the ones of the names of the tags, in between the marks
  of them: "%artist% - %title%" is the name of the one who made the song
  and the name of it.
*/
std::string FormatSongTitle(const SongTag &tag, const std::string &file,
                             const std::string &format);

#endif
