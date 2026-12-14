/*
  The files of a skin.

  The skin of the player is a directory with the bitmaps of the windows
  and the texts that go with them.  The functions here read them, the
  same way the client of windows does.
*/

#ifndef NULLSOFT_WINAMP_SKIN_FILES_H
#define NULLSOFT_WINAMP_SKIN_FILES_H

#include <stddef.h>

#include <string>
#include <vector>

#include "../platform/mac/win_gdi.h"

/*
  Joins the directory and the name of a file of the skin.  The path of
  the skin comes as wide characters, the files are read as bytes.
*/
void SkinPath(char *out, size_t size, const wchar_t *directory, const char *name);

/*
  Loads a bitmap of the skin.  The name of the file is tried as it is and
  in small letters, because the skins of the windows use both.  The skin
  that is built into the player is used when the directory does not hold
  one.
*/
SkinBitmapHandle LoadSkinBitmap(const wchar_t *directory, const wchar_t *builtinDirectory,
                                const char *name);

/*
  The point of the spline that goes through the keys, the same way the
  client of windows finds it.  The keys are the values between them, and
  the frame is the place of the point in the spline.
*/
void SkinSplinePoint(const float *keys, int numKeys, float frame, float *out);

/*
  Reads the colours and the font of the songs of the playlist out of the
  pledit.txt of the skin.  The colours that are not in the file keep the
  value that they have.
*/
void LoadPlaylistStyle(const wchar_t *directory, const wchar_t *builtinDirectory,
                       SkinColor *normal, SkinColor *current, SkinColor *background,
                       SkinColor *selected, wchar_t *font, int fontSize);

/*
  The number of the colours of the visualiser of the skin.
*/
#define SKIN_VIS_COLORS 24

/*
  Reads the colours of the visualiser out of the viscolor.txt of the
  skin.  The colours that are not in the file keep the value that they
  have, so the colours of the client of windows are the ones that are
  used when the skin does not have a file of its own.
*/
void LoadVisColors(const wchar_t *directory, const wchar_t *builtinDirectory,
                   SkinColor *colors);

/*
  Says if the directory holds the bitmap of the window of the player,
  which is what makes a directory a skin.
*/
bool SkinHasMainBitmap(const std::string &directory);

/*
  The kinds of skin that the browser of the skins can show.  A skin is
  either a directory of its own or a file that comes as an archive, the
  same way the client of windows has them.
*/
enum SkinType
{
  /* a skin that is unpacked in a directory */
  SKIN_TYPE_DIRECTORY,

  /* a skin that comes as an archive: wsz, zip or wal */
  SKIN_TYPE_ARCHIVE,

  /* the skin that is built into the player */
  SKIN_TYPE_DEFAULT
};

/*
  The information of a skin that is installed, the same way the client of
  windows keeps it.
*/
struct SkinInfo
{
  /* the name of the skin */
  std::string name;

  /* the one who made the skin */
  std::string author;

  /* the version of the skin */
  std::string version;

  /* what is written about the skin */
  std::string comment;

  /* the directory the skin is read out of: the directory of the skin,
     or the directory the archive of the skin is unpacked into */
  std::wstring directory;

  /* the kind of the skin */
  SkinType type = SKIN_TYPE_DIRECTORY;

  /* the file of the skin when it comes as an archive */
  std::wstring file;
};

/*
  The skins that are in a directory are looked for, the same way the
  client of windows looks for them: every directory that has the bitmap
  of the window of the player in it is a skin, and so is every archive
  of a skin that is in the directory.  The list is put in order by the
  name of the skins.
*/
std::vector<SkinInfo> SkinList(const wchar_t *directory);

/*
  The row of the skin that is built into the player.  It is the first of
  the list of the browser of the skins, for the player can always go back
  to the skin of it.
*/
SkinInfo SkinDefault(const wchar_t *builtinDirectory);

/*
  The directory of the skin that is used.  A skin that is not there is
  the skin that is built into the player, for the settings can name a
  skin that was taken away, or the skin of a version of the player that
  was moved.
*/
const wchar_t *SkinDirectoryInUse(const wchar_t *directory, const wchar_t *builtinDirectory);

/*
  The skins that the browser of the skins shows: the skin that is built
  into the player first, and then the skins that are in the directory.
*/
std::vector<SkinInfo> SkinListWithDefault(const wchar_t *directory, const wchar_t *builtinDirectory);

/*
  The path of the skin that is kept in the settings.  The skin that is
  built into the player is kept as nothing, for the player comes up with
  it when the settings name no skin, and so it comes up with it even when
  the app is moved.
*/
std::wstring SkinForSettings(const wchar_t *skinDirectory, const wchar_t *builtinDirectory);

/*
  The information of a skin is read out of the file of it, the same way
  the client of windows reads it.  The name of the skin is the name of
  the directory when the file is not there.
*/
SkinInfo SkinReadInfo(const wchar_t *directory, const std::string &name);

/*
  A skin of the directory is taken at random, the same way the client of
  windows takes one when the switch of the random skin is on.  The
  directory of the skin is put into the name, and nothing is put there
  when there is no skin to take.
*/
std::wstring SkinRandom(const wchar_t *directory);

#endif
