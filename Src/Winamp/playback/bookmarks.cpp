/*
  The bookmarks of the player.

  The bookmarks are the songs that are kept for later, the same way the
  client of windows keeps them.  They are in a file of text, and the way
  to the song and its name come one after the other in it.
*/

#include "bookmarks.h"

#include "../text.h"

#include <stdio.h>

/*
  The directory the file of the bookmarks is in.  The file of them has
  the name the client of windows gives it.
*/
void Bookmarks::setDirectory(const wchar_t *directory)
{
  this->directory = directory ? directory : L"";

  path = this->directory;
  if (!path.empty() && path[path.size() - 1] != L'/')
    path += L'/';

  path += L"Winamp.bm";
}

Bookmarks::Bookmarks() = default;

/*
  A song is put in the list of the bookmarks, the same way the client of
  windows puts it there: the way to the song and its name are written
  into the file of the bookmarks.
*/
bool Bookmarks::add(const wchar_t *file, const wchar_t *title)
{
  if (!file || !file[0] || !title || !title[0])
    return false;

  std::string fileBytes = Utf8FromWide(file);
  std::string nameBytes = Utf8FromWide(title);

  /* the file of the bookmarks is in the directory of the settings */
  std::string place = Utf8FromWide(path);

  FILE *handle = fopen(place.c_str(), "a+t");
  if (!handle)
    return false;

  fprintf(handle, "%s\n%s\n", fileBytes.c_str(), nameBytes.c_str());
  fclose(handle);

  return true;
}

/*
  The bookmarks that are in the file are read out of it, the same way the
  client of windows reads them out of it.
*/
std::vector<Bookmark> Bookmarks::list() const
{
  std::vector<Bookmark> bookmarks;

  std::string place = Utf8FromWide(path);

  FILE *handle = fopen(place.c_str(), "rb");
  if (!handle)
    return bookmarks;

  /* the way to the song and its name come one after the other */
  char line[4096];

  while (fgets(line, sizeof(line), handle))
  {
    /* the end of the line is left out */
    size_t length = strlen(line);
    while (length > 0 && (line[length - 1] == '\n' || line[length - 1] == '\r'))
      line[--length] = 0;

    if (!length)
      continue;

    Bookmark bookmark;
    bookmark.file = WideFromUtf8(line, length);

    /* the name of the song comes next */
    if (!fgets(line, sizeof(line), handle))
      break;

    length = strlen(line);
    while (length > 0 && (line[length - 1] == '\n' || line[length - 1] == '\r'))
      line[--length] = 0;

    bookmark.title = WideFromUtf8(line, length);

    bookmarks.push_back(bookmark);
  }

  fclose(handle);

  return bookmarks;
}

/*
  A bookmark is taken out of the file, the same way the client of windows
  takes it out.
*/
bool Bookmarks::remove(int index)
{
  std::vector<Bookmark> bookmarks = list();

  if (index < 0 || index >= (int)bookmarks.size())
    return false;

  bookmarks.erase(bookmarks.begin() + index);

  std::string place = Utf8FromWide(path);

  FILE *handle = fopen(place.c_str(), "wb");
  if (!handle)
    return false;

  for (size_t i = 0; i < bookmarks.size(); i++)
  {
    std::string file = Utf8FromWide(bookmarks[i].file);
    std::string title = Utf8FromWide(bookmarks[i].title);

    fprintf(handle, "%s\n%s\n", file.c_str(), title.c_str());
  }

  fclose(handle);

  return true;
}

/*
  The way to the song and its name of a bookmark are changed, the same
  way the client of windows changes them: the file of the bookmarks is
  written again with the change in it.
*/
bool Bookmarks::set(int index, const wchar_t *file, const wchar_t *title)
{
  if (!file || !file[0] || !title || !title[0])
    return false;

  std::vector<Bookmark> bookmarks = list();

  if (index < 0 || index >= (int)bookmarks.size())
    return false;

  bookmarks[(size_t)index].file = file;
  bookmarks[(size_t)index].title = title;

  std::string place = Utf8FromWide(path);

  FILE *handle = fopen(place.c_str(), "wb");
  if (!handle)
    return false;

  for (size_t i = 0; i < bookmarks.size(); i++)
  {
    std::string theFile = Utf8FromWide(bookmarks[i].file);
    std::string theTitle = Utf8FromWide(bookmarks[i].title);

    fprintf(handle, "%s\n%s\n", theFile.c_str(), theTitle.c_str());
  }

  fclose(handle);

  return true;
}

/*
  All the bookmarks are taken out of the file, the same way the client of
  windows takes them out.
*/
bool Bookmarks::clear()
{
  std::string place = Utf8FromWide(path);

  FILE *handle = fopen(place.c_str(), "wb");
  if (!handle)
    return false;

  fclose(handle);

  return true;
}
