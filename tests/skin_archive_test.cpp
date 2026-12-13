/*
  Checks the reading of the skins that come as an archive.

  A skin of the windows comes as a file with the extension wsz, which is
  an archive of the same kind as a zip file.  The test makes an archive
  with the two ways of packing that are used, and checks that the files
  come out of it unchanged.
*/

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>

#include <zlib.h>

#include "../Src/Winamp/skin/skin_archive.h"

/* the file that is written */
static void PutNumber(FILE *file, unsigned int number, int bytes)
{
  for (int i = 0; i < bytes; i++)
    fputc((int)((number >> (i * 8)) & 0xFF), file);
}

static void PutText(FILE *file, const char *text)
{
  fwrite(text, 1, strlen(text), file);
}

/*
  Writes the file into the archive.  The method is 0 for a file that is
  stored as it is, and 8 for a file that is packed.
*/
static void AddFile(FILE *archive, const char *name, const char *content,
                    int method, unsigned int *offset)
{
  unsigned int nameLength = (unsigned int)strlen(name);
  unsigned int contentLength = (unsigned int)strlen(content);

  unsigned char packed[4096];
  unsigned int packedLength = 0;

  if (method == 8)
  {
    z_stream stream;
    memset(&stream, 0, sizeof(stream));

    if (deflateInit2(&stream, Z_DEFAULT_COMPRESSION, Z_DEFLATED, -MAX_WBITS, 8,
                     Z_DEFAULT_STRATEGY) != Z_OK)
    {
      printf("FAIL: cannot pack the file\n");
      exit(1);
    }

    stream.next_in = (Bytef *)content;
    stream.avail_in = contentLength;
    stream.next_out = packed;
    stream.avail_out = sizeof(packed);

    deflate(&stream, Z_FINISH);
    packedLength = (unsigned int)(sizeof(packed) - stream.avail_out);
    deflateEnd(&stream);
  }
  else
  {
    // the data of the file is not a string
    memcpy(packed, content, contentLength); // NOLINT(bugprone-not-null-terminated-result)
    packedLength = contentLength;
  }

  *offset = (unsigned int)ftell(archive);

  /* the header of the file */
  PutNumber(archive, 0x04034b50, 4);
  PutNumber(archive, 20, 2);        /* the version that is needed */
  PutNumber(archive, 0, 2);         /* the flags */
  PutNumber(archive, (unsigned int)method, 2);
  PutNumber(archive, 0, 2);         /* the time */
  PutNumber(archive, 0, 2);         /* the day */
  PutNumber(archive, 0, 4);         /* the sum that checks the file */
  PutNumber(archive, packedLength, 4);
  PutNumber(archive, contentLength, 4);
  PutNumber(archive, nameLength, 2);
  PutNumber(archive, 0, 2);         /* the extra field */

  PutText(archive, name);
  fwrite(packed, 1, packedLength, archive);
}

/*
  Writes the directory of the archive.  It holds one entry for every file
  of the archive.
*/
struct Entry
{
  char name[256];
  unsigned int method;
  unsigned int packedLength;
  unsigned int contentLength;
  unsigned int offset;
};

static void AddDirectory(FILE *archive, Entry *entries, int count,
                         unsigned int *directoryOffset)
{
  *directoryOffset = (unsigned int)ftell(archive);

  for (int i = 0; i < count; i++)
  {
    Entry *entry = &entries[i];
    unsigned int nameLength = (unsigned int)strlen(entry->name);

    PutNumber(archive, 0x02014b50, 4);
    PutNumber(archive, 20, 2);      /* the version that made it */
    PutNumber(archive, 20, 2);      /* the version that is needed */
    PutNumber(archive, 0, 2);       /* the flags */
    PutNumber(archive, entry->method, 2);
    PutNumber(archive, 0, 2);       /* the time */
    PutNumber(archive, 0, 2);       /* the day */
    PutNumber(archive, 0, 4);       /* the sum that checks the file */
    PutNumber(archive, entry->packedLength, 4);
    PutNumber(archive, entry->contentLength, 4);
    PutNumber(archive, nameLength, 2);
    PutNumber(archive, 0, 2);       /* the extra field */
    PutNumber(archive, 0, 2);       /* the comment */
    PutNumber(archive, 0, 2);       /* the disk */
    PutNumber(archive, 0, 2);       /* the attributes of the file */
    PutNumber(archive, 0, 4);       /* the attributes of the file */
    PutNumber(archive, entry->offset, 4);

    PutText(archive, entry->name);
  }
}

static void AddEnd(FILE *archive, unsigned int directoryOffset, int count)
{
  PutNumber(archive, 0x06054b50, 4);
  PutNumber(archive, 0, 2);         /* the disk */
  PutNumber(archive, 0, 2);         /* the disk of the directory */
  PutNumber(archive, (unsigned int)count, 2);
  PutNumber(archive, (unsigned int)count, 2);
  PutNumber(archive, (unsigned int)(ftell(archive) - directoryOffset), 4);
  PutNumber(archive, directoryOffset, 4);
  PutNumber(archive, 0, 2);         /* the comment */
}

/* reads a file and compares it with what it should be */
static bool CheckFile(const char *directory, const char *name, const char *expected)
{
  char path[1024];
  snprintf(path, sizeof(path), "%s/%s", directory, name);

  FILE *file = fopen(path, "rb");
  if (!file)
  {
    printf("FAIL: %s is not in the archive\n", name);
    return false;
  }

  char content[4096];
  size_t got = fread(content, 1, sizeof(content) - 1, file);
  content[got] = 0;
  fclose(file);

  if (strcmp(content, expected) != 0)
  {
    printf("FAIL: %s does not have the text it should have\n", name);
    return false;
  }

  return true;
}

int main(int argc, char **argv)
{
  const char *directory = (argc > 1 ? argv[1] : "/tmp");
  const char *archivePath = (argc > 2 ? argv[2] : "/tmp/winamp-skin-test.wsz");

  /* the files of the skin */
  const char *stored = "MAIN.BMP";
  const char *storedText = "the file that is stored as it is";
  const char *packed = "cbuttons.bmp";
  const char *packedText = "the file that is packed with the deflate of the archives";

  FILE *archive = fopen(archivePath, "wb");
  if (!archive)
  {
    printf("FAIL: cannot make the archive\n");
    return 1;
  }

  Entry entries[2];
  memset(entries, 0, sizeof(entries));

  AddFile(archive, stored, storedText, 0, &entries[0].offset);
  entries[0].name[0] = 0;
  strlcpy(entries[0].name, stored, sizeof(entries[0].name));
  entries[0].method = 0;
  entries[0].contentLength = (unsigned int)strlen(storedText);
  entries[0].packedLength = entries[0].contentLength;

  AddFile(archive, packed, packedText, 8, &entries[1].offset);
  strlcpy(entries[1].name, packed, sizeof(entries[1].name));
  entries[1].method = 8;
  entries[1].contentLength = (unsigned int)strlen(packedText);
  entries[1].packedLength = entries[1].contentLength;

  unsigned int directoryOffset = 0;
  AddDirectory(archive, entries, 2, &directoryOffset);
  AddEnd(archive, directoryOffset, 2);

  fclose(archive);

  /* the archive is unpacked */
  char path[1024];
  snprintf(path, sizeof(path), "%s/winamp-skin-test", directory);
  mkdir(path, 0755);

  if (!SkinArchive::Unpack(archivePath, path))
  {
    printf("FAIL: cannot unpack the archive\n");
    return 1;
  }

  bool ok = true;

  if (!CheckFile(path, stored, storedText))
    ok = false;
  if (!CheckFile(path, packed, packedText))
    ok = false;

  if (ok)
    printf("ok: the files of the archive come out of it\n");
  else
    return 1;

  /* an archive that is not there is not unpacked */
  if (SkinArchive::Unpack("/tmp/winamp-there-is-no-such-archive.wsz", path))
  {
    printf("FAIL: an archive that is not there is unpacked\n");
    return 1;
  }

  printf("ok: an archive that is not there is not unpacked\n");
  return 0;
}
