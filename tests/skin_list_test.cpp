/*
  Checks the list of the skins that the browser of the skins shows.

  The browser looks in the directory of the skins, and every skin that is
  in it is shown: a directory that has the bitmap of the window of the
  player in it, and the archives of the skins (wsz, zip and wal), the same
  way the client of windows has them.
*/

#include <dirent.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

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

/* how many skins of a name are in the list */
static size_t CountSkins(const std::vector<SkinInfo> &skins, const char *name)
{
  size_t count = 0;

  for (size_t i = 0; i < skins.size(); i++)
  {
    if (skins[i].name == name)
      count++;
  }

  return count;
}

/* removes a directory and everything in it */
static void RemoveTree(const std::string &path)
{
  DIR *dir = opendir(path.c_str());
  if (dir)
  {
    struct dirent *entry;
    while ((entry = readdir(dir)) != NULL)
    {
      if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0)
        continue;

      std::string child = path + "/" + entry->d_name;

      struct stat info;
      if (stat(child.c_str(), &info) == 0 && S_ISDIR(info.st_mode))
        RemoveTree(child);
      else
        unlink(child.c_str());
    }

    closedir(dir);
  }

  rmdir(path.c_str());
}

int main(int argc, char **argv)
{
  const char *directory = (argc > 1 ? argv[1] : "/tmp");

  char place[1024];
  snprintf(place, sizeof(place), "%s/winamp-skin-list", directory);

  /* the directory of the test is made empty */
  RemoveTree(place);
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

  /*
    The skins that are unpacked are in a folder of their own, and that
    folder is not a skin of its own.
  */
  char hidden[1024];
  snprintf(hidden, sizeof(hidden), "%s/.unpacked", place);
  mkdir(hidden, 0755);

  char hiddenSkin[1024];
  snprintf(hiddenSkin, sizeof(hiddenSkin), "%s/Packed", hidden);
  mkdir(hiddenSkin, 0755);

  char hiddenBitmap[1024];
  snprintf(hiddenBitmap, sizeof(hiddenBitmap), "%s/main.bmp", hiddenSkin);
  MakeFile(hiddenBitmap, "the bitmap of the window of the player");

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
  const SkinInfo *zippedSkin = FindSkin(skins, "Zipped");
  if (!zippedSkin || zippedSkin->type != SKIN_TYPE_ARCHIVE)
  {
    printf("FAIL: the archive whose extension is in small letters is not an archive\n");
    return 1;
  }

  /* the archive of the skin has the file of it, and the directory it is
     unpacked into */
  if (packed->file != WideFromUtf8(archive))
  {
    printf("FAIL: the archive of the skin does not have the file of it\n");
    return 1;
  }

  if (packed->directory != WideFromUtf8(SkinArchive::UnpackedPath(archive)))
  {
    printf("FAIL: the archive of the skin does not have the directory it is unpacked into\n");
    return 1;
  }

  /* the folder of the skins that are unpacked is not a skin of its own */
  if (CountSkins(skins, "Packed") != 1)
  {
    printf("FAIL: the folder of the skins that are unpacked is in the list\n");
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

  /* the skin that is built into the player is the first of the list */
  {
    std::wstring builtin = WideFromUtf8(place);

    std::vector<SkinInfo> withDefault = SkinListWithDefault(wide.c_str(), builtin.c_str());

    if (withDefault.empty() || withDefault[0].type != SKIN_TYPE_DEFAULT)
    {
      printf("FAIL: the skin that is built into the player is not the first of the list\n");
      return 1;
    }

    if (withDefault[0].name != "Default")
    {
      printf("FAIL: the skin that is built into the player has not the name of it\n");
      return 1;
    }

    if (withDefault[0].directory != builtin)
    {
      printf("FAIL: the skin that is built into the player does not have the directory of it\n");
      return 1;
    }

    /* the skins of the directory come after it */
    if (withDefault.size() != skins.size() + 1)
    {
      printf("FAIL: the list of the skins does not hold the skins of the directory\n");
      return 1;
    }

    for (size_t i = 0; i < skins.size(); i++)
    {
      if (withDefault[i + 1].name != skins[i].name)
      {
        printf("FAIL: the skins of the directory are not in the list after the skin that is built into the player\n");
        return 1;
      }
    }
  }

  /* the list holds the skin that is built into the player even when there is no skin at all */
  {
    std::vector<SkinInfo> empty = SkinListWithDefault(L"/there/is/no/such/place", L"/the/skin/of/the/player");

    if (empty.size() != 1 || empty[0].type != SKIN_TYPE_DEFAULT)
    {
      printf("FAIL: the list does not hold the skin that is built into the player\n");
      return 1;
    }
  }

  /* a skin that is not there is the skin that is built into the player */
  {
    std::wstring builtin = WideFromUtf8(place);

    if (wcscmp(SkinDirectoryInUse(L"/there/is/no/such/skin", builtin.c_str()), builtin.c_str()) != 0)
    {
      printf("FAIL: a skin that is not there is not the skin that is built into the player\n");
      return 1;
    }

    if (wcscmp(SkinDirectoryInUse(builtin.c_str(), L"/the/skin/of/the/player"), builtin.c_str()) != 0)
    {
      printf("FAIL: the skin that is there is not the skin that is used\n");
      return 1;
    }
  }

  /* the skin that is built into the player is kept in the settings as nothing */
  if (SkinForSettings(L"/skins/Base", L"/the/skin/of/the/player").empty())
  {
    printf("FAIL: the skin of the user is not kept in the settings\n");
    return 1;
  }

  if (!SkinForSettings(L"/the/skin/of/the/player", L"/the/skin/of/the/player").empty())
  {
    printf("FAIL: the skin that is built into the player is kept in the settings\n");
    return 1;
  }

  if (!SkinForSettings(nullptr, L"/the/skin/of/the/player").empty())
  {
    printf("FAIL: there is no skin to keep in the settings\n");
    return 1;
  }

  /* the directory of the test is let go */
  RemoveTree(place);

  printf("ok: the browser of the skins shows the skins of the directory\n");
  return 0;
}
