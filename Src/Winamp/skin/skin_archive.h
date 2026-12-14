/*
  The skins of the player that come as an archive.

  A skin of the windows is a file with the extension wsz, which is an
  archive of the same kind as a zip file.  The client unpacks it and
  reads the bitmaps of the skin out of the directory that comes from it.
*/

#ifndef NULLSOFT_WINAMP_SKIN_ARCHIVE_H
#define NULLSOFT_WINAMP_SKIN_ARCHIVE_H

#include <stddef.h>

#include <string>

namespace SkinArchive {

/*
  Says if the path is a file that comes as the archive of a skin: a wsz,
  a zip or a wal.  The client of windows has such skins as well.
*/
bool IsArchive(const char *path);

/*
  The folder the archive is unpacked into.  It is a folder of its own,
  beside the archive, so that the skins that are unpacked are not taken
  for skins of the user, and so that the skins of the user are not
  taken for the archive.
*/
std::string UnpackFolder(const char *archive);

/*
  The directory the archive is unpacked into.  It is the same place
  every time, so that the skin of the archive is found again when the
  player starts.
*/
std::string UnpackedPath(const char *archive);

/*
  Unpacks the archive into a directory.  The name of every file keeps the
  directories it has in the archive.
*/
bool Unpack(const char *archive, const char *directory);

/*
  Unpacks the archive into a directory of its own, whose name is the name
  of the archive.  The path of the directory that is made is put into the
  path.
*/
bool UnpackToSkinDirectory(const char *archive, const char *directory,
                           char *path, size_t pathLength);

} /* namespace SkinArchive */

#endif
