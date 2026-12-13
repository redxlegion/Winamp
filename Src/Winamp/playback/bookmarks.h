/*
  The bookmarks of the player.

  The bookmarks are the songs that are kept for later, the same way the
  client of windows keeps them.  They are in a file of text, and the way
  to the song and its name come one after the other in it.
*/

#ifndef NULLSOFT_WINAMP_BOOKMARKS_H
#define NULLSOFT_WINAMP_BOOKMARKS_H

#include <wchar.h>

#include <string>
#include <vector>

/*
  A bookmark of the player: the way to a song and its name.
*/
struct Bookmark
{
  /* the way to the song */
  std::wstring file;

  /* the name of the song */
  std::wstring title;
};

class Bookmarks
{
public:
  Bookmarks();

  /* the directory the file of the bookmarks is in */
  void setDirectory(const wchar_t *directory);

  /* the file of the bookmarks */
  const std::wstring &getPath() const { return path; }

  /*
    A song is put in the list of the bookmarks, the same way the client
    of windows puts it there.
  */
  bool add(const wchar_t *file, const wchar_t *title);

  /* the bookmarks that are in the file */
  std::vector<Bookmark> list() const;

  /* a bookmark is taken out of the file */
  bool remove(int index);

  /*
    The way to the song and its name of a bookmark are changed, the same
    way the client of windows changes them.
  */
  bool set(int index, const wchar_t *file, const wchar_t *title);

  /* all the bookmarks are taken out of the file */
  bool clear();

private:
  /* the directory of the settings of the player */
  std::wstring directory;

  /* the file of the bookmarks */
  std::wstring path;
};

#endif
