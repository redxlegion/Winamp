/*
  The files of a skin.

  The skin of the player is a directory with the bitmaps of the windows
  and the texts that go with them.  The functions here read them, the
  same way the client of windows does.
*/

#include "skin_files.h"

#include "skin_archive.h"

#include "../text.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <algorithm>
#include <dirent.h>
#include <bfc/wasabi_std.h>
#include <sys/stat.h>
#include <wchar.h>

void SkinPath(char *out, size_t size, const wchar_t *directory, const char *name)
{
  out[0] = 0;
  if (!directory || !directory[0])
    return;

  size_t at = 0;
  for (; directory[at] && at < size - 2; at++)
    out[at] = (char)(directory[at] < 128 ? directory[at] : '?');
  out[at] = 0;

  if (at && out[at - 1] != '/')
  {
    out[at++] = '/';
    out[at] = 0;
  }

  strncat(out, name, size - strlen(out) - 1);
}

SkinBitmapHandle LoadSkinBitmap(const wchar_t *directory, const wchar_t *builtinDirectory,
                                const char *name)
{
  /* the name of the file, as it is and in small letters */
  char names[2][256];
  int count = 0;

  names[count][0] = 0;
  size_t length = 0;
  for (; name[length] && length < sizeof(names[0]) - 1; length++)
    names[count][length] = name[length];
  names[count][length] = 0;
  count++;

  if (length)
  {
    bool different = false;
    for (size_t i = 0; i < length; i++)
    {
      char c = name[i];
      char lower = (c >= 'A' && c <= 'Z') ? (char)(c - 'A' + 'a') : c;
      if (lower != c)
        different = true;
      names[count][i] = lower;
    }
    names[count][length] = 0;

    /* the name is only tried again when it is written differently */
    if (different)
      count++;
  }

  for (int which = 0; which < count; which++)
  {
    for (int place = 0; place < 2; place++)
    {
      const wchar_t *from = (place == 0 ? directory : builtinDirectory);
      if (!from || !from[0])
        continue;

      char path[1024];
      SkinPath(path, sizeof(path), from, names[which]);
      if (!path[0])
        continue;

      wchar_t wide[1024];
      std::wstring name = WideFromUtf8(path);
      size_t i = 0;
      for (; name[i] && i < sizeof(wide) / sizeof(*wide) - 1; i++)
        wide[i] = name[i];
      wide[i] = 0;

      SkinBitmapHandle bitmap = SkinLoadBitmapFile(wide);
      if (bitmap)
        return bitmap;
    }
  }

  return NULL;
}

/*
  Reads the colours and the font of the songs of the playlist out of the
  pledit.txt of the skin.  The file holds the colours as they are written
  in the skins of the windows: a number with a # in front of it.
*/
static bool ReadPlaylistStyle(const wchar_t *directory, const wchar_t *builtinDirectory,
                              SkinColor *normal, SkinColor *current, SkinColor *background,
                              SkinColor *selected, wchar_t *font, int fontSize)
{
  char path[1024];
  SkinPath(path, sizeof(path), directory, "pledit.txt");

  FILE *file = path[0] ? fopen(path, "r") : NULL;
  if (!file && builtinDirectory && builtinDirectory[0])
  {
    SkinPath(path, sizeof(path), builtinDirectory, "pledit.txt");
    file = path[0] ? fopen(path, "r") : NULL;
  }

  if (!file)
    return false;

  bool inText = false;
  bool found = false;
  char line[1024];

  while (fgets(line, sizeof(line), file))
  {
    char *start = line;
    while (*start == ' ' || *start == '\t')
      start++;

    if (*start == '[')
    {
      char *end = strchr(start, ']');
      if (end)
      {
        size_t length = (size_t)(end - start - 1);
        inText = (length == 4 && strncasecmp(start + 1, "Text", 4) == 0);
      }
      continue;
    }

    if (!inText)
      continue;

    char *equals = strchr(start, '=');
    if (!equals)
      continue;

    *equals = 0;
    char *name = start;
    char *value = equals + 1;

    /* the name of the key */
    char *nameEnd = name + strlen(name);
    while (nameEnd > name && (nameEnd[-1] == ' ' || nameEnd[-1] == '\t'))
      *--nameEnd = 0;

    /* the value of the key */
    while (*value == ' ' || *value == '\t')
      value++;

    char *valueEnd = value + strlen(value);
    while (valueEnd > value && (valueEnd[-1] == ' ' || valueEnd[-1] == '\t' ||
                                valueEnd[-1] == '\r' || valueEnd[-1] == '\n'))
      *--valueEnd = 0;

    if (strcasecmp(name, "Font") == 0)
    {
      if (value[0])
      {
        std::wstring name = WideFromUtf8(value);
        size_t at = 0;
        for (; name[at] && at < (size_t)fontSize - 1; at++)
          font[at] = name[at];
        font[at] = 0;
      }
      continue;
    }

    /* the colours */
    SkinColor *color = NULL;
    if (strcasecmp(name, "Normal") == 0)
      color = normal;
    else if (strcasecmp(name, "Current") == 0)
      color = current;
    else if (strcasecmp(name, "NormalBG") == 0)
      color = background;
    else if (strcasecmp(name, "SelectedBG") == 0)
      color = selected;

    if (!color || !value[0])
      continue;

    if (*value == '#')
      value++;

    unsigned long number = strtoul(value, NULL, 16);

    /*
      The colours of the skin have no transparency of their own, so the
      colour that is filled in is always whole.

      The colours of the file are written as they are written in the
      screen, with the red first.  The drawing of the client of windows
      takes them the other way about, with the red last, so the red and
      the blue are put the other way about here.  A colour that is the
      same in every channel is the same either way.
    */
    *color = (SkinColor)(0xFF000000 |
                         ((number & 0xFF) << 16) |
                         (number & 0xFF00) |
                         ((number >> 16) & 0xFF));
    found = true;
  }

  fclose(file);
  return found;
}

void LoadPlaylistStyle(const wchar_t *directory, const wchar_t *builtinDirectory,
                       SkinColor *normal, SkinColor *current, SkinColor *background,
                       SkinColor *selected, wchar_t *font, int fontSize)
{
  ReadPlaylistStyle(directory, builtinDirectory, normal, current, background, selected,
                    font, fontSize);
}

/*
  The colours of the visualiser of the client of windows.  They are used
  when the skin does not have a viscolor.txt of its own.  The first colour
  is the background of the visualiser, the second one is the colour of the
  dots of it, the colours from the third one to the eighteenth one are the
  colours of the analyser, from the red at the top of a bar to the green
  at the bottom of it, and the last ones are the colours of the
  oscilloscope and of the marks of the analyser.
*/
static const unsigned char kDefaultVisColors[SKIN_VIS_COLORS][3] = {
  {   0,   0,   0 },   /*  0: the background */
  {  24,  24,  41 },   /*  1: the dots of the grid */
  { 239,  49,  16 },   /*  2: the top of a bar */
  { 206,  41,  16 },
  { 214,  90,   0 },
  { 214, 102,   0 },
  { 214, 115,   0 },
  { 198, 123,   8 },
  { 222, 165,  24 },
  { 214, 181,  33 },
  { 189, 222,  41 },
  { 148, 222,  33 },
  {  41, 206,  16 },
  {  50, 190,  16 },
  {  57, 181,  16 },
  {  49, 156,   8 },
  {  41, 148,   0 },
  {  24, 132,   8 },   /* 17: the bottom of a bar */
  { 255, 255, 255 },   /* 18: the colours of the oscilloscope */
  { 214, 214, 222 },
  { 181, 189, 189 },
  { 160, 170, 175 },
  { 148, 156, 165 },
  { 150, 150, 150 }    /* 23: the mark of the analyser */
};

/*
  Reads the colours of the visualiser out of the viscolor.txt of the
  skin.  The file holds one colour on every line, the three parts of it
  separated by commas, the same way the client of windows reads it.
*/
static bool ReadVisColors(const wchar_t *directory, const wchar_t *builtinDirectory,
                          SkinColor *colors)
{
  char path[1024];
  SkinPath(path, sizeof(path), directory, "viscolor.txt");

  FILE *file = path[0] ? fopen(path, "r") : NULL;
  if (!file && builtinDirectory && builtinDirectory[0])
  {
    SkinPath(path, sizeof(path), builtinDirectory, "viscolor.txt");
    file = path[0] ? fopen(path, "r") : NULL;
  }

  if (!file)
    return false;

  char line[1024];
  int color = 0;

  while (color < SKIN_VIS_COLORS && fgets(line, sizeof(line), file))
  {
    /* the lines that say nothing are skipped */
    char *at = line;
    while (*at == ' ' || *at == '\t')
      at++;
    if (*at < '0' || *at > '9')
      continue;

    int part[3] = { 0, 0, 0 };
    for (int i = 0; i < 3; i++)
    {
      while (*at == ' ' || *at == ',' || *at == '\t')
        at++;

      int value = 0;
      int digits = 0;
      while (*at >= '0' && *at <= '9')
      {
        value = value * 10 + (*at - '0');
        at++;
        digits++;
      }

      if (!digits)
        break;

      part[i] = value;
    }

    if (part[0] > 255) part[0] = 255;
    if (part[1] > 255) part[1] = 255;
    if (part[2] > 255) part[2] = 255;

    colors[color] = (SkinColor)(0xFF000000 | ((part[2] & 0xFF) << 16) |
                                 ((part[1] & 0xFF) << 8) | (part[0] & 0xFF));
    color++;
  }

  fclose(file);
  return color > 0;
}

void LoadVisColors(const wchar_t *directory, const wchar_t *builtinDirectory,
                   SkinColor *colors)
{
  if (!colors)
    return;

  for (int i = 0; i < SKIN_VIS_COLORS; i++)
  {
    colors[i] = (SkinColor)(0xFF000000 |
                             ((kDefaultVisColors[i][2] & 0xFF) << 16) |
                             ((kDefaultVisColors[i][1] & 0xFF) << 8) |
                             (kDefaultVisColors[i][0] & 0xFF));
  }

  ReadVisColors(directory, builtinDirectory, colors);
}

/*
  The point of the spline that goes through the keys.  This is the spline
  of the client of windows, which is used for the curve of the equalizer.
*/
void SkinSplinePoint(const float *keys, int numKeys, float frame, float *out)
{
  if (!keys || !out || numKeys < 4)
  {
    if (out)
      *out = 0;
    return;
  }

  /* the shape of the spline */
  const float tension = 0.1f;
  const float continuity = 0.0f;
  const float bias = 0.0f;

  float a = (1 - tension) * (1 + continuity) * (1 + bias);
  float b = (1 - tension) * (1 - continuity) * (1 - bias);
  float c = (1 - tension) * (1 - continuity) * (1 + bias);
  float d = (1 - tension) * (1 + continuity) * (1 - bias);

  float v1 = -a / 2.0f;
  float t1 = v1;
  float u1 = a;

  float u2 = (-6 - 2 * a + 2 * b + c) / 2.0f;
  float v2 = (a - b) / 2.0f;
  float t2 = (4 + a - b - c) / 2.0f;

  float t3 = (-4 + b + c - d) / 2.0f;

  float u3 = (6 - 2 * b - c + d) / 2.0f;
  float v3 = b / 2.0f;

  float t4 = d / 2.0f;
  float u4 = -t4;

  /* the keys that are around the place of the point */
  int i0 = (int)frame;
  int i_1 = i0 - 1;
  while (i_1 < 0)
    i_1 += numKeys;

  int i1 = i0 + 1;
  while (i1 >= numKeys)
    i1 -= numKeys;

  int i2 = i0 + 2;
  while (i2 >= numKeys)
    i2 -= numKeys;

  float time1 = frame - (float)((int)frame);
  float time2 = time1 * time1;
  float time3 = time2 * time1;

  a = t1 * keys[i_1] + t2 * keys[i0] + t3 * keys[i1] + t4 * keys[i2];
  b = u1 * keys[i_1] + u2 * keys[i0] + u3 * keys[i1] + u4 * keys[i2];
  c = v1 * keys[i_1] + v2 * keys[i0] + v3 * keys[i1];

  *out = a * time3 + b * time2 + c * time1 + keys[i0];
}

/*
  The information of a skin is read out of the file of it, the same way
  the client of windows reads it.  The file is a text that has the name
  of the skin, the one who made it, the version of it and what is
  written about it in it.
*/
SkinInfo SkinReadInfo(const wchar_t *directory, const std::string &name)
{
  SkinInfo info;

  info.name = name;
  info.directory = directory ? directory : L"";
  info.type = SKIN_TYPE_DIRECTORY;

  if (!directory || !directory[0])
    return info;

  /* the file of the information of the skin */
  std::string path = Utf8FromWide(directory);

  if (!path.empty() && path[path.size() - 1] != '/')
    path += '/';

  path += "skininfo.xml";

  FILE *file = fopen(path.c_str(), "rb");
  if (!file)
    return info;

  /* the file is small, so it is read at once */
  char buffer[16384];
  size_t length = fread(buffer, 1, sizeof(buffer) - 1, file);
  fclose(file);

  buffer[length] = 0;

  std::string text(buffer, length);

  /* the words of the file are looked for */
  static const char *tags[] = {"name", "author", "version", "comment"};
  std::string *places[] = {&info.name, &info.author, &info.version, &info.comment};

  for (size_t i = 0; i < sizeof(tags) / sizeof(tags[0]); i++)
  {
    std::string open = std::string("<") + tags[i] + ">";
    std::string close = std::string("</") + tags[i] + ">";

    size_t at = text.find(open);
    if (at == std::string::npos)
      continue;

    at += open.size();

    size_t end = text.find(close, at);
    if (end == std::string::npos)
      continue;

    *places[i] = text.substr(at, end - at);
  }

  /* the name of the directory is the name of the skin when the file has
     no name in it */
  if (info.name.empty())
    info.name = name;

  return info;
}

/*
  Says if the directory holds the bitmap of the window of the player,
  which is what makes a directory a skin.
*/
bool SkinHasMainBitmap(const std::string &directory)
{
  if (directory.empty())
    return false;

  std::string path = directory;
  if (path[path.size() - 1] == '/')
    path = path.substr(0, path.size() - 1);

  static const char *bitmaps[] = {"/main.bmp", "/MAIN.BMP", "/Main.bmp"};

  struct stat info;
  for (size_t i = 0; i < sizeof(bitmaps) / sizeof(bitmaps[0]); i++)
  {
    if (stat((path + bitmaps[i]).c_str(), &info) == 0 && S_ISREG(info.st_mode))
      return true;
  }

  return false;
}

/*
  The name of a file of a skin, without the extension of it.  It is the
  name the client of windows gives to a skin.
*/
static std::string SkinNameWithoutExtension(const std::string &name)
{
  size_t at = name.find_last_of('.');
  if (at == std::string::npos || at == 0)
    return name;

  return name.substr(0, at);
}

/*
  The skins that are in a directory are looked for, the same way the
  client of windows looks for them: every directory that has the bitmap
  of the window of the player in it is a skin, and so is every archive
  of a skin that is in the directory.
*/
std::vector<SkinInfo> SkinList(const wchar_t *directory)
{
  std::vector<SkinInfo> skins;

  if (!directory || !directory[0])
    return skins;

  std::string path = Utf8FromWide(directory);

  if (!path.empty() && path[path.size() - 1] != '/')
    path += '/';

  DIR *place = opendir(path.c_str());
  if (!place)
    return skins;

  struct dirent *entry;
  while ((entry = readdir(place)) != NULL)
  {
    /* the things whose name begins with a dot are of no use */
    if (entry->d_name[0] == '.')
      continue;

    std::string name = entry->d_name;
    if (name == ".." || name == ".")
      continue;

    std::string full = path + name;

    struct stat info;
    if (stat(full.c_str(), &info) != 0)
      continue;

    if (!S_ISDIR(info.st_mode))
    {
      /* the archives of the skins are skins as well */
      if (!SkinArchive::IsArchive(full.c_str()))
        continue;

      SkinInfo archive;
      archive.name = SkinNameWithoutExtension(name);
      archive.type = SKIN_TYPE_ARCHIVE;

      /* the file of the archive, and the directory it is unpacked into */
      archive.file = WideFromUtf8(full);
      archive.directory = WideFromUtf8(SkinArchive::UnpackedPath(full.c_str()));

      skins.push_back(archive);
      continue;
    }

    /* the skin has the bitmap of the window of the player in it */
    if (!SkinHasMainBitmap(full))
      continue;

    /* the directory of the skin */
    SkinInfo skin = SkinReadInfo(WideFromUtf8(full).c_str(), name);
    skin.type = SKIN_TYPE_DIRECTORY;

    skins.push_back(skin);
  }

  closedir(place);

  /* the list is put in order by the name of the skins */
  std::sort(skins.begin(), skins.end(),
            [](const SkinInfo &a, const SkinInfo &b) {
    return strcasecmp(a.name.c_str(), b.name.c_str()) < 0;
  });

  return skins;
}

/*
  The row of the skin that is built into the player.  It is the first of
  the list of the browser of the skins, for the player can always go back
  to the skin of it.
*/
SkinInfo SkinDefault(const wchar_t *builtinDirectory)
{
  SkinInfo info;

  info.name = "Default";
  info.type = SKIN_TYPE_DEFAULT;
  info.directory = builtinDirectory ? builtinDirectory : L"";

  return info;
}

/*
  The directory of the skin that is used.  A skin that is not there is
  the skin that is built into the player, for the settings can name a
  skin that was taken away, or the skin of a version of the player that
  was moved.
*/
const wchar_t *SkinDirectoryInUse(const wchar_t *directory, const wchar_t *builtinDirectory)
{
  if (directory && directory[0])
  {
    std::string path = Utf8FromWide(directory);
    if (!path.empty() && path[path.size() - 1] != '/')
      path += '/';

    struct stat info;
    if (stat(path.c_str(), &info) == 0 && S_ISDIR(info.st_mode))
      return directory;
  }

  return builtinDirectory ? builtinDirectory : L"";
}

/*
  The skins that the browser of the skins shows: the skin that is built
  into the player first, and then the skins that are in the directory.
*/
std::vector<SkinInfo> SkinListWithDefault(const wchar_t *directory, const wchar_t *builtinDirectory)
{
  std::vector<SkinInfo> skins;

  skins.push_back(SkinDefault(builtinDirectory));

  std::vector<SkinInfo> found = SkinList(directory);
  skins.insert(skins.end(), found.begin(), found.end());

  return skins;
}

/*
  The path of the skin that is kept in the settings.  The skin that is
  built into the player is kept as nothing, for the player comes up with
  it when the settings name no skin, and so it comes up with it even when
  the app is moved.
*/
std::wstring SkinForSettings(const wchar_t *skinDirectory, const wchar_t *builtinDirectory)
{
  if (!skinDirectory || !skinDirectory[0])
    return std::wstring();

  if (builtinDirectory && builtinDirectory[0] && !wcscmp(skinDirectory, builtinDirectory))
    return std::wstring();

  return std::wstring(skinDirectory);
}

/*
  A skin of the directory is taken at random, the same way the client of
  windows takes one when the switch of the random skin is on.  The
  directory of the skin is put into the name, and nothing is put there
  when there is no skin to take.
*/
std::wstring SkinRandom(const wchar_t *directory)
{
  std::wstring chosen;

  if (!directory || !directory[0])
    return chosen;

  std::string path = Utf8FromWide(directory);

  if (!path.empty() && path[path.size() - 1] != '/')
    path += '/';

  /* the skins that are in the directory */
  std::vector<std::string> skins;

  DIR *place = opendir(path.c_str());
  if (!place)
    return chosen;

  struct dirent *entry;
  while ((entry = readdir(place)) != NULL)
  {
    std::string name = entry->d_name;

    /* the things whose name begins with a dot are of no use */
    if (name[0] == '.')
      continue;

    std::string full = path + name;

    struct stat info;

    /* the archives of the skins are skins as well */
    if (SkinArchive::IsArchive(full.c_str()))
    {
      skins.push_back(full);
      continue;
    }

    /* the directories that have the bitmap of the window in them */
    if (stat(full.c_str(), &info) != 0 || !S_ISDIR(info.st_mode))
      continue;

    if (SkinHasMainBitmap(full))
      skins.push_back(full);
  }

  closedir(place);

  if (skins.empty())
    return chosen;

  /* one of the skins is taken */
  size_t at = (size_t)Wasabi::Std::random((int)skins.size());

  return WideFromUtf8(skins[at]);
}
