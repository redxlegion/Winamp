/*
  Checks the list of the skins that the browser of the skins shows.

  The browser looks in the directory of the skins, and every skin that is
  in it is shown: a directory that has the bitmap of the window of the
  player in it, and the archives of the skins (wsz, zip and wal), the same
  way the client of windows has them.
*/

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>

#include "../Src/Winamp/skin/skin_archive.h"
#include "../Src/Winamp/skin/skin_files.h"
#include "../Src/Winamp/text.h"

/* makes a file with a little text in it */
static bool MakeFile(const char *path, const char *text)
{
  FILE *file = fopen(path, "wb");
  if (!file)
    return false;

  fwrite(text, 1, strlen(text), file);
  fclose(file);

  return true;
}

/* looks for a skin of a name in the list */
static const SkinInfo *FindSkin(const std::vector<SkinInfo> &skins, const char *name)
{
  for (size_t i = 0; i < skins.size(); i++)
  {
    if (skins[i].name == name)
      return &skins[i];
  }

  return nullptr;
}

int main(int argc, char **argv)
{
  const char *directory = (argc > 1 ? argv[1] : "/tmp");

  char place[1024];
  snprintf(place, sizeof(place), "%s/winamp-skin-list", directory);
  mkdir(place, 0755);

  /* the directory of a skin that is unpacked */
  char unpacked[1024];
  snprintf(unpacked, sizeof(unpacked), "%s/Unpacked", place);
  mkdir(unpacked, 0755);

  char bitmap[1024];
  snprintf(bitmap, sizeof(bitmap), "%s/main.bmp", unpacked);
  if (!MakeFile(bitmap, "the bitmap of the window of the player"))
  {
    printf("FAIL: cannot make the directory of the skin\n");
    return 1;
  }

  /* a directory without a bitmap of the player is not a skin */
  char other[1024];
  snprintf(other, sizeof(other), "%s/NotASkin", place);
  mkdir(other, 0755);

  char text[1024];
  snprintf(text, sizeof(text), "%s/notes.txt", other);
  MakeFile(text, "this directory is not a skin");

  /* the archives of the skins are skins as well */
  char archive[1024];
  snprintf(archive, sizeof(archive), "%s/Packed.wsz", place);
  MakeFile(archive, "not a real archive, but the name of it is the one of a skin");

  char zipped[1024];
  snprintf(zipped, sizeof(zipped), "%s/Zipped.ZIP", place);
  MakeFile(zipped, "the name of the extension is in small letters too");

  /* the list of the skins */
  std::wstring wide = WideFromUtf8(place);
  std::vector<SkinInfo> skins = SkinList(wide.c_str());

  /* the directory of the skin that is unpacked */
  const SkinInfo *skin = FindSkin(skins, "Unpacked");
  if (!skin)
  {
    printf("FAIL: the skin that is unpacked is not in the list\n");
    return 1;
  }

  if (skin->type != SKIN_TYPE_DIRECTORY)
  {
    printf("FAIL: the skin that is unpacked is not of the kind of a directory\n");
    return 1;
  }

  /* the archive of a skin */
  const SkinInfo *packed = FindSkin(skins, "Packed");
  if (!packed)
  {
    printf("FAIL: the archive of the skin is not in the list\n");
    return 1;
  }

  if (packed->type != SKIN_TYPE_ARCHIVE)
  {
    printf("FAIL: the archive of the skin is not of the kind of an archive\n");
    return 1;
  }

  /* the extension of the archive is in small letters too */
  if (!FindSkin(skins, "Zipped"))
  {
    printf("FAIL: the archive whose extension is in small letters is not in the list\n");
    return 1;
  }

  /* a directory without the bitmap of the player is not a skin */
  if (FindSkin(skins, "NotASkin"))
  {
    printf("FAIL: a directory that is not a skin is in the list\n");
    return 1;
  }

  /* the archive is told apart from the directory of a skin */
  if (!SkinArchive::IsArchive(archive))
  {
    printf("FAIL: the archive of the skin is not told as one\n");
    return 1;
  }

  if (SkinArchive::IsArchive(unpacked))
  {
    printf("FAIL: the directory of a skin is told as an archive\n");
    return 1;
  }

  if (SkinArchive::IsArchive(text))
  {
    printf("FAIL: a file that is not an archive is told as one\n");
    return 1;
  }

  printf("ok: the browser of the skins shows the skins of the directory\n");
  return 0;
}
