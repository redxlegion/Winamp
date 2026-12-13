/*
  The names of the songs of the ogg.

  The names of a song of the ogg are in the comments of the file of it,
  the same way the client of windows reads them out of them with the
  plugin of the vorbis.  The comments are read out of the file with the
  library of the vorbis, and they are written back into it with the
  editor of the comments, the same way the plugin of the client of
  windows does it.
*/

#ifndef NULLSOFT_WINAMP_OGG_TAG_H
#define NULLSOFT_WINAMP_OGG_TAG_H

#include <wchar.h>

#include "tag.h"

/*
  The names of a song of the ogg are read out of the comments of the file
  of it.  The names that the file has not got are left alone.
*/
bool OggTagRead(const wchar_t *file, SongTag *tag);

/*
  The names of a song of the ogg are written into the comments of the file
  of it.  The names that are not in the file are written into it, and the
  ones that are in it are written over.
*/
bool OggTagWrite(const wchar_t *file, const SongTag *tag);

/*
  The rate that is given to a song is written into the comments of the
  file of it, the same way the client of windows writes it into the file
  of a song of the ogg.
*/
bool OggTagWriteRating(const wchar_t *file, int rating);

/*
  The picture of the album of a song of the ogg is read out of the
  comments of the file of it, the same way the client of windows reads it
  out of them.
*/
bool OggPictureRead(const wchar_t *file, std::string *data, std::string *kind);

/*
  The picture of the album of a song of the ogg is written into the
  comments of the file of it.  The picture that is in the file is
  written over.  The data is the bytes of the picture and the kind is the
  kind of it, like "image/jpeg".  The picture that is in the file is
  taken out when the data is nothing.
*/
bool OggPictureWrite(const wchar_t *file, const char *data, size_t length,
                     const char *kind);

#endif
