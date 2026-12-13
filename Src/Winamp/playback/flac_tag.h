/*
  The names of the songs of the flac.

  The names of a song of the flac are in the comments of the file of it,
  the same way the client of windows reads them out of them with the
  plugin of the flac.  The comments are read out of the file with the
  library of the flac, and they are written back into it with it, the
  same way the plugin of the client of windows does it.
*/

#ifndef NULLSOFT_WINAMP_FLAC_TAG_H
#define NULLSOFT_WINAMP_FLAC_TAG_H

#include <wchar.h>

#include "tag.h"

/*
  The names of a song of the flac are read out of the comments of the file
  of it.  The names that the file has not got are left alone.
*/
bool FlacTagRead(const wchar_t *file, SongTag *tag);

/*
  The names of a song of the flac are written into the comments of the
  file of it.  The names that are not in the file are written into it,
  and the ones that are in it are written over.
*/
bool FlacTagWrite(const wchar_t *file, const SongTag *tag);

/*
  The rate that is given to a song is written into the comments of the
  file of it, the same way the client of windows writes it into the file
  of a song of the flac.
*/
bool FlacTagWriteRating(const wchar_t *file, int rating);

/*
  The picture of the album of a song of the flac is read out of the blocks
  of the metadata of the file of it, the same way the client of windows
  reads it out of them.
*/
bool FlacPictureRead(const wchar_t *file, std::string *data, std::string *kind);

/*
  The picture of the album of a song of the flac is written into the
  blocks of the metadata of the file of it.  The picture that is in the
  file is written over.  The data is the bytes of the picture and the
  kind is the kind of it, like "image/jpeg".  The picture that is in the
  file is taken out when the data is nothing.
*/
bool FlacPictureWrite(const wchar_t *file, const char *data, size_t length,
                      const char *kind);

#endif
