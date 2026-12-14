/*
  The skins of the player that come as an archive.

  A skin of the windows is a file with the extension wsz, which is an
  archive of the same kind as a zip file.  The client unpacks it and
  reads the bitmaps of the skin out of the directory that comes from it.
*/

#include "skin_archive.h"

#include <dirent.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <unistd.h>

#include <zlib.h>

namespace SkinArchive {

/*
  Says if the path is a file that comes as the archive of a skin: a wsz,
  a zip or a wal.  The client of windows has such skins as well.
*/
bool IsArchive(const char *path)
{
  if (!path || !path[0])
    return false;

  /* the name of the file, without the path in front of it */
  const char *name = strrchr(path, '/');
  name = name ? name + 1 : path;

  /* the extension of it, in small letters */
  const char *dot = strrchr(name, '.');
  if (!dot || !dot[1])
    return false;

  char extension[8];
  size_t at = 0;
  for (; dot[1 + at] && at < sizeof(extension) - 1; at++)
  {
    char c = dot[1 + at];
    if (c >= 'A' && c <= 'Z')
      c = (char)(c - 'A' + 'a');
    extension[at] = c;
  }
  extension[at] = 0;

  if (strcmp(extension, "wsz") != 0 && strcmp(extension, "zip") != 0 &&
      strcmp(extension, "wal") != 0)
    return false;

  /* a directory of the name of the archive is not an archive */
  struct stat info;
  if (stat(path, &info) != 0)
    return false;

  return !S_ISDIR(info.st_mode);
}

/*
  The name of the archive, without the path in front of it and without
  the extension of it.
*/
static bool ArchiveName(const char *archive, char *name, size_t size)
{
  if (!archive || !archive[0] || !name || !size)
    return false;

  /* the name of the file, without the path in front of it */
  const char *base = strrchr(archive, '/');
  base = base ? base + 1 : archive;

  size_t at = 0;
  for (; base[at] && at < size - 1; at++)
    name[at] = base[at];
  name[at] = 0;

  /* the extension of the archive is not part of the name */
  while (at > 0 && name[at - 1] != '.')
    at--;
  if (at > 0)
    name[at - 1] = 0;

  return name[0] != 0;
}

/*
  The folder the archive is unpacked into.  It is a folder of its own,
  beside the archive, so that the skins that are unpacked are not taken
  for skins of the user, and so that the skins of the user are not
  taken for the archive.
*/
std::string UnpackFolder(const char *archive)
{
  std::string place = archive ? archive : "";

  size_t slash = place.find_last_of('/');
  if (slash == std::string::npos)
    place = ".";
  else if (slash == 0)
    place = "/";
  else
    place = place.substr(0, slash);

  return place + "/.unpacked";
}

/*
  The directory the archive is unpacked into.  It is the same place
  every time, so that the skin of the archive is found again when the
  player starts.
*/
std::string UnpackedPath(const char *archive)
{
  char name[256];
  if (!ArchiveName(archive, name, sizeof(name)))
    return std::string();

  return UnpackFolder(archive) + "/" + name;
}

/* the end of the central directory of the archive */
static const unsigned int END_OF_CENTRAL_DIRECTORY = 0x06054b50;
/* the header of every file of the archive */
static const unsigned int FILE_HEADER = 0x04034b50;
/* the central directory of the archive */
static const unsigned int CENTRAL_DIRECTORY = 0x02014b50;

/* the size of the block that is read at once */
static const size_t BLOCK_SIZE = 64 * 1024;

/* the file that is read */
class Reader
{
public:
  explicit Reader(FILE *file) : file(file), at(0), length(0), ok(true) {}

  /* the size of the file */
  long size()
  {
    if (!file)
      return 0;

    if (at == 0)
    {
      long here = ftell(file);
      fseek(file, 0, SEEK_END);
      length = ftell(file);
      fseek(file, here, SEEK_SET);
    }

    return length;
  }

  /* goes to a place of the file */
  bool seek(long where)
  {
    if (!file)
      return false;

    if (fseek(file, where, SEEK_SET) != 0)
    {
      ok = false;
      return false;
    }

    at = where;
    return true;
  }

  /* reads a number of bytes */
  size_t read(void *into, size_t length)
  {
    if (!file)
      return 0;

    size_t got = fread(into, 1, length, file);
    if (got != length)
      ok = false;

    at += (long)got;
    return got;
  }

  /*
    Reads a number of bytes at a place of the file.  The place the file is
    at does not change, so that the reading of the directory of the
    archive is not disturbed by the reading of the files.
  */
  size_t readAt(long where, void *into, size_t length)
  {
    long saved = at;

    if (!seek(where))
      return 0;

    size_t got = read(into, length);

    at = saved;
    if (fseek(file, at, SEEK_SET) != 0)
      ok = false;

    return got;
  }

  bool isGood() const { return ok; }

private:
  FILE *file;
  long at;
  long length;
  bool ok;
};

/* the number of the bytes that are read as one */
static unsigned int ReadNumber(const unsigned char *bytes, int of)
{
  return (unsigned int)bytes[of] |
         ((unsigned int)bytes[of + 1] << 8) |
         ((unsigned int)bytes[of + 2] << 16) |
         ((unsigned int)bytes[of + 3] << 24);
}

/* the number of the bytes that are read as two */
static unsigned int ReadShort(const unsigned char *bytes, int of)
{
  return (unsigned int)bytes[of] | ((unsigned int)bytes[of + 1] << 8);
}

/*
  Finds the central directory of the archive.  It is at the end of the
  file, and the last entry of it says where it starts.
*/
static bool FindCentralDirectory(Reader *reader, long *start, long *count)
{
  long size = reader->size();
  if (size < 22)
    return false;

  /* the entry of the central directory is at most 22 bytes plus a comment */
  long window = size < (long)(BLOCK_SIZE + 22) ? size : (long)(BLOCK_SIZE + 22);

  unsigned char *bytes = (unsigned char *)malloc((size_t)window);
  if (!bytes)
    return false;

  bool found = false;

  for (long back = 22; back <= window && !found; back++)
  {
    long where = size - back;
    if (reader->readAt(where, bytes, 22) != 22)
      break;

    if (ReadNumber(bytes, 0) != END_OF_CENTRAL_DIRECTORY)
      continue;

    unsigned int entries = ReadShort(bytes, 10);
    unsigned int offset = ReadNumber(bytes, 16);

    *count = (long)entries;
    *start = (long)offset;
    found = true;
  }

  free(bytes);
  return found;
}

/*
  Unpacks the files of the archive into a directory.  The name of every
  file keeps the directories it has in the archive.
*/
bool Unpack(const char *archive, const char *directory)
{
  FILE *file = fopen(archive, "rb");
  if (!file)
    return false;

  Reader reader(file);

  long start = 0;
  long count = 0;
  if (!FindCentralDirectory(&reader, &start, &count))
  {
    fclose(file);
    return false;
  }

  /* the central directory holds one entry for every file */
  unsigned char entry[46];
  bool ok = true;

  /* the reading starts at the beginning of the central directory */
  if (!reader.seek(start))
  {
    fclose(file);
    return false;
  }

  for (long i = 0; i < count && ok; i++)
  {
    if (reader.read(entry, 46) != 46)
    {
      ok = false;
      break;
    }

    if (ReadNumber(entry, 0) != CENTRAL_DIRECTORY)
    {
      ok = false;
      break;
    }

    unsigned int flags = ReadShort(entry, 8);
    unsigned int method = ReadShort(entry, 10);
    unsigned int compressed = ReadNumber(entry, 20);
    unsigned int nameLength = ReadShort(entry, 28);
    unsigned int extraLength = ReadShort(entry, 30);
    unsigned int commentLength = ReadShort(entry, 32);
    unsigned int localOffset = ReadNumber(entry, 42);

    char name[1024];
    if (nameLength >= sizeof(name))
      nameLength = (unsigned int)sizeof(name) - 1;

    if (reader.read(name, nameLength) != nameLength)
    {
      ok = false;
      break;
    }
    name[nameLength] = 0;

    /* the extra field and the comment come after the name */
    if (extraLength || commentLength)
    {
      char skip[1024];
      size_t left = extraLength + commentLength;
      while (left)
      {
        size_t want = left < sizeof(skip) ? left : sizeof(skip);
        if (reader.read(skip, want) != want)
        {
          ok = false;
          break;
        }
        left -= want;
      }

      if (!ok)
        break;
    }

    /*
      The name of the file of the skin is the last part of the name in the
      archive, and the directories it is in are made before it is put
      there.
    */
    const char *slash = strrchr(name, '/');
    const char *fileName = name;
    char sub[1024];
    sub[0] = 0;

    if (slash)
    {
      size_t length = (size_t)(slash - name);
      if (length >= sizeof(sub))
        length = sizeof(sub) - 1;

      memcpy(sub, name, length);
      sub[length] = 0;
      fileName = slash + 1;
    }

    if (!fileName[0])
      continue;

    /* the directories of the archive are made */
    if (sub[0])
    {
      char path[2048];
      snprintf(path, sizeof(path), "%s/%s", directory, sub);
      mkdir(path, 0755);
    }

    /* the local header of the file says where the name of the file is */
    unsigned char local[30];
    if (reader.readAt((long)localOffset, local, 30) != 30)
    {
      ok = false;
      break;
    }

    unsigned int localNameLength = ReadShort(local, 26);
    unsigned int localExtraLength = ReadShort(local, 28);

    /*
      When the archive was made while it was written, the sizes are only
      in the local header of the file, and the ones of the directory are
      not there.
    */
    if (flags & 8)
    {
      compressed = ReadNumber(local, 18);
    }

    long where = (long)localOffset + 30 + (long)localNameLength + (long)localExtraLength;

    char path[2048];
    snprintf(path, sizeof(path), "%s/%s", directory, fileName);

    FILE *out = fopen(path, "wb");
    if (!out)
    {
      ok = false;
      break;
    }

    if (method == 0)
    {
      /* the file is stored as it is */
      unsigned char *buffer = (unsigned char *)malloc(compressed ? compressed : 1);
      if (!buffer || reader.readAt(where, buffer, compressed) != compressed)
      {
        free(buffer);
        fclose(out);
        ok = false;
        break;
      }

      fwrite(buffer, 1, compressed, out);
      free(buffer);
    }
    else if (method == 8)
    {
      /* the file is packed with the deflate of the archives */
      z_stream stream;
      memset(&stream, 0, sizeof(stream));

      stream.next_in = NULL;
      stream.avail_in = 0;

      if (inflateInit2(&stream, -MAX_WBITS) != Z_OK)
      {
        fclose(out);
        ok = false;
        break;
      }

      unsigned char *in = (unsigned char *)malloc(BLOCK_SIZE);
      unsigned char *out_buffer = (unsigned char *)malloc(BLOCK_SIZE);

      if (!in || !out_buffer)
      {
        free(in);
        free(out_buffer);
        inflateEnd(&stream);
        fclose(out);
        ok = false;
        break;
      }

      long left = (long)compressed;
      bool done = false;

      while (!done)
      {
        if (stream.avail_in == 0 && left > 0)
        {
          size_t want = (size_t)(left < (long)BLOCK_SIZE ? left : (long)BLOCK_SIZE);
          if (reader.readAt(where, in, want) != want)
          {
            ok = false;
            break;
          }

          stream.next_in = in;
          stream.avail_in = (uInt)want;
          where += (long)want;
          left -= (long)want;
        }

        stream.next_out = out_buffer;
        stream.avail_out = (uInt)BLOCK_SIZE;

        int result = inflate(&stream, Z_NO_FLUSH);
        size_t got = BLOCK_SIZE - stream.avail_out;

        if (got)
          fwrite(out_buffer, 1, got, out);

        if (result == Z_STREAM_END)
        {
          done = true;
        }
        else if (result == Z_OK || result == Z_BUF_ERROR)
        {
          /*
            The last piece of the file may still bring the end of the
            data, so the reading goes on until it says that it is at the
            end.
          */
          if (result == Z_OK && (got || stream.avail_in != 0 || left > 0))
            continue;
          /* there is nothing left to read and nothing came out */
          ok = false;
          break;
        }
        else
        {
          ok = false;
          break;
        }
      }

      free(in);
      free(out_buffer);
      inflateEnd(&stream);
    }
    else
    {
      /* the way of packing is not known */
      fclose(out);
      ok = false;
      break;
    }

    fclose(out);
  }

  fclose(file);
  return ok;
}

/*
  Removes a directory tree: every file and every subdirectory of it, and
  the directory itself.  The path is not passed to a shell, so a skin
  whose name holds a quote cannot break the command.
*/
static void RemoveDirectoryTree(const char *path)
{
  DIR *dir = opendir(path);
  if (!dir)
    return;

  struct dirent *entry;
  while ((entry = readdir(dir)) != NULL)
  {
    if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0)
      continue;

    char child[4096];
    snprintf(child, sizeof(child), "%s/%s", path, entry->d_name);

    struct stat st;
    if (stat(child, &st) == 0 && S_ISDIR(st.st_mode))
      RemoveDirectoryTree(child);
    else
      unlink(child);
  }
  closedir(dir);

  rmdir(path);
}

/*
  Makes a directory that holds the skin of the archive.  The directory is
  made out of the name of the archive, in the directory of the skins.
*/
bool UnpackToSkinDirectory(const char *archive, const char *directory,
                           char *path, size_t pathLength)
{
  /* the name of the archive without the path and without the extension */
  char name[256];
  if (!ArchiveName(archive, name, sizeof(name)))
    return false;

  snprintf(path, pathLength, "%s/%s", directory, name);

  /* the directory is made, and what is in it from before is cleared */
  mkdir(directory, 0755);

  RemoveDirectoryTree(path);

  if (mkdir(path, 0755) != 0)
    return false;

  if (!Unpack(archive, path))
  {
    RemoveDirectoryTree(path);
    return false;
  }

  return true;
}

} /* namespace SkinArchive */
