/*
  The list of the songs of the player.

  The list holds the songs, the one that plays, the ones that are chosen
  and the place of the list that the playlist window shows.
*/

#include "playlist.h"

#include "../text.h"

#include <algorithm>
#include <set>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <bfc/wasabi_std.h>

Playlist::Playlist()
  : current(-1),
    offset(0),
    randomIndex(0),
    shuffleMorphRate(50)
{
}

const wchar_t *Playlist::getFile(int index) const
{
  if (index < 0 || index >= (int)entries.size())
    return NULL;

  return entries[index].file.c_str();
}

const wchar_t *Playlist::getTitle(int index) const
{
  if (index < 0 || index >= (int)entries.size())
    return NULL;

  return entries[index].title.c_str();
}

int Playlist::getLength(int index) const
{
  if (index < 0 || index >= (int)entries.size())
    return -1;

  return entries[index].length;
}

/*
  The name of a song is the name of the file without the directory and
  without the ending of it.
*/
void Playlist::titleFromFile(const wchar_t *file, wchar_t *title, int maxCharacters)
{
  if (!title || maxCharacters <= 0)
    return;

  title[0] = 0;

  if (!file)
    return;

  const wchar_t *start = file;
  for (const wchar_t *c = file; *c; c++)
  {
    if (*c == '/' || *c == '\\')
      start = c + 1;
  }

  int at = 0;
  for (; start[at] && at < maxCharacters - 1; at++)
  {
    if (start[at] == '.')
      break;
    title[at] = start[at];
  }
  title[at] = 0;
}

void Playlist::addFile(const wchar_t *file)
{
  addFileAt((int)entries.size(), file);
}

/*
  A song goes into the list at the place of it, the same way the client
  of windows puts a song in the list when the files are dropped on the
  window of the list of the songs.  The song that plays stays the same
  song, so its place in the list changes when the song comes before it.
*/
void Playlist::addFileAt(int index, const wchar_t *file)
{
  if (!file || !file[0])
    return;

  if (index < 0)
    index = 0;
  if (index > (int)entries.size())
    index = (int)entries.size();

  Entry entry;
  entry.file = file;
  entry.length = -1;
  entry.rating = -1;
  entry.selected = false;

  wchar_t title[512];
  titleFromFile(file, title, 512);
  entry.title = title;

  entries.insert(entries.begin() + index, entry);

  /* the song that plays stays the same song */
  if (current >= index)
    current++;

  /* the table of the songs that play in a random order is made again */
  randomTable.clear();
}

void Playlist::clear()
{
  entries.clear();
  current = -1;
  offset = 0;

  /* the table of the songs that play in a random order is empty */
  randomTable.clear();
  randomIndex = 0;
}

/*
  A song is taken out of the list.  The song that plays stays the same,
  so the number of it changes when it comes before the song that plays.
*/
int Playlist::remove(int index)
{
  if (index < 0 || index >= (int)entries.size())
    return -1;

  entries.erase(entries.begin() + index);

  /* the table of the songs that play in a random order is made again */
  randomTable.clear();

  if (current == index)
    current = -1;
  else if (current > index)
    current--;

  if (offset > index)
    offset--;

  return index;
}

/*
  A song goes from one place of the list to another, the same way the
  client of windows moves it when it is taken with the mouse.  The song
  that plays stays the one that plays.
*/
void Playlist::move(int from, int to)
{
  if (from < 0 || from >= (int)entries.size())
    return;

  if (to < 0 || to >= (int)entries.size())
    return;

  if (from == to)
    return;

  Entry song = entries[from];
  entries.erase(entries.begin() + from);
  entries.insert(entries.begin() + to, song);

  /* the song that plays is still the one that plays */
  if (current == from)
    current = to;
  else if (from < current && to >= current)
    current--;
  else if (from > current && to <= current)
    current++;

  /* the table of the songs that play in a random order is made again */
  randomTable.clear();
}

/*
  The songs that are chosen are taken out of the list.  The files of the
  songs stay on the disk.
*/
void Playlist::removeSelected()
{
  for (int i = (int)entries.size() - 1; i >= 0; i--)
  {
    if (entries[i].selected)
      remove(i);
  }
}

void Playlist::setInfo(int index, const wchar_t *title, int length)
{
  if (index < 0 || index >= (int)entries.size())
    return;

  if (title && title[0])
    entries[index].title = title;

  entries[index].length = length;
}

/*
  The names of a song are kept in the list, for the list can be put in
  order by them, the same way the client of windows does it.  The rate
  that is given to the song is kept with them.
*/
void Playlist::setNames(int index, const wchar_t *artist, const wchar_t *album, int rating)
{
  if (index < 0 || index >= (int)entries.size())
    return;

  entries[index].artist = artist ? artist : L"";
  entries[index].album = album ? album : L"";
  entries[index].rating = rating;
}

const wchar_t *Playlist::getArtist(int index) const
{
  if (index < 0 || index >= (int)entries.size())
    return NULL;

  return entries[index].artist.c_str();
}

const wchar_t *Playlist::getAlbum(int index) const
{
  if (index < 0 || index >= (int)entries.size())
    return NULL;

  return entries[index].album.c_str();
}

int Playlist::getRating(int index) const
{
  if (index < 0 || index >= (int)entries.size())
    return -1;

  return entries[index].rating;
}

/*
  The file of a song is changed, and the name of the song comes out of
  the new file, the same way the client of windows does it when the name
  of a song of the list is changed.
*/
void Playlist::setFile(int index, const wchar_t *file, const wchar_t *title, int length)
{
  if (index < 0 || index >= (int)entries.size())
    return;

  if (!file || !file[0])
    return;

  entries[index].file = file;

  if (title && title[0])
    entries[index].title = title;
  else
  {
    wchar_t fromFile[512];
    titleFromFile(file, fromFile, 512);
    entries[index].title = fromFile;
  }

  entries[index].length = length;
}

bool Playlist::isSelected(int index) const
{
  if (index < 0 || index >= (int)entries.size())
    return false;

  return entries[index].selected;
}

void Playlist::setSelected(int index, bool value)
{
  if (index < 0 || index >= (int)entries.size())
    return;

  entries[index].selected = value;
}

void Playlist::toggle(int index)
{
  if (index < 0 || index >= (int)entries.size())
    return;

  entries[index].selected = !entries[index].selected;
}

void Playlist::swap(int a, int b)
{
  if (a < 0 || a >= (int)entries.size())
    return;

  if (b < 0 || b >= (int)entries.size())
    return;

  std::swap(entries[a], entries[b]);

  /* the song that plays is the one it was */
  if (current == a)
    current = b;
  else if (current == b)
    current = a;

  /* the table of the songs that play in a random order is made again */
  randomTable.clear();
}

void Playlist::select(int index, bool add)
{
  if (index < 0 || index >= (int)entries.size())
    return;

  if (!add)
  {
    for (size_t i = 0; i < entries.size(); i++)
      entries[i].selected = (i == (size_t)index);
  }
  else
  {
    entries[index].selected = !entries[index].selected;
  }
}

void Playlist::selectAll()
{
  for (size_t i = 0; i < entries.size(); i++)
    entries[i].selected = true;
}

void Playlist::selectNone()
{
  for (size_t i = 0; i < entries.size(); i++)
    entries[i].selected = false;
}

void Playlist::selectInvert()
{
  for (size_t i = 0; i < entries.size(); i++)
    entries[i].selected = !entries[i].selected;
}

int Playlist::getSelectedCount() const
{
  int count = 0;
  for (size_t i = 0; i < entries.size(); i++)
  {
    if (entries[i].selected)
      count++;
  }

  return count;
}

/*
  The songs that are chosen are taken out of the list, and the rest
  stays, the same way the client of windows crops the list.
*/
void Playlist::cropSelected()
{
  /* the song that plays is remembered by its name */
  std::wstring playing = playingFile();

  std::vector<Entry> kept;

  for (size_t i = 0; i < entries.size(); i++)
  {
    if (!entries[i].selected)
      kept.push_back(entries[i]);
  }

  entries.swap(kept);

  /* the table of the songs that play in a random order is made again */
  randomTable.clear();

  /* the song that plays is the one it was */
  current = -1;
  for (size_t i = 0; i < entries.size(); i++)
  {
    if (entries[i].file == playing)
    {
      current = (int)i;
      break;
    }
  }
}

/*
  The songs whose file is not there any more are taken out of the list.
  The number of them is given back.
*/
int Playlist::removeMissing()
{
  std::vector<Entry> kept;
  int removed = 0;

  for (size_t i = 0; i < entries.size(); i++)
  {
    if (fileIsThere(entries[i].file))
      kept.push_back(entries[i]);
    else
      removed++;
  }

  entries.swap(kept);

  /* the table of the songs that play in a random order is made again */
  randomTable.clear();

  if (current >= (int)entries.size())
    current = (int)entries.size() - 1;

  return removed;
}

/*
  The songs that are in the list more than once are taken out of it, the
  same way the client of windows takes them out.
*/
int Playlist::removeDuplicates()
{
  /* the song that plays is remembered by its name */
  std::wstring playing = playingFile();

  std::vector<Entry> kept;
  std::set<std::wstring> seen;
  int removed = 0;

  for (size_t i = 0; i < entries.size(); i++)
  {
    if (seen.find(entries[i].file) != seen.end())
    {
      removed++;
      continue;
    }

    seen.insert(entries[i].file);
    kept.push_back(entries[i]);
  }

  entries.swap(kept);

  /* the table of the songs that play in a random order is made again */
  randomTable.clear();

  /* the song that plays is the one it was */
  current = -1;
  for (size_t i = 0; i < entries.size(); i++)
  {
    if (entries[i].file == playing)
    {
      current = (int)i;
      break;
    }
  }

  return removed;
}

/*
  The songs that are chosen are moved up or down in the list, the same way
  the client of windows moves them with the menu of the list.
*/
void Playlist::moveSelected(int places)
{
  if (places == 0 || entries.size() < 2)
    return;

  /* the song that plays is remembered by its name */
  std::wstring playing = playingFile();

  if (places < 0)
  {
    /* the songs go up: every song that is chosen swaps with the one
       above it, and the ones that are chosen stay in their order */
    for (size_t i = 1; i < entries.size(); i++)
    {
      if (!entries[i].selected || entries[i - 1].selected)
        continue;

      std::swap(entries[i], entries[i - 1]);
    }
  }
  else
  {
    /* the songs go down: every song that is chosen swaps with the one
       below it, and the ones that are chosen stay in their order */
    for (size_t i = entries.size() - 1; i > 0; i--)
    {
      if (!entries[i - 1].selected || entries[i].selected)
        continue;

      std::swap(entries[i], entries[i - 1]);
    }
  }

  /* the table of the songs that play in a random order is made again */
  randomTable.clear();

  /* the song that plays is the one it was */
  current = -1;
  for (size_t i = 0; i < entries.size(); i++)
  {
    if (entries[i].file == playing)
    {
      current = (int)i;
      break;
    }
  }
}

/*
  The list of the songs is put in the other order, the same way the
  client of windows puts it in the other order.
*/
void Playlist::reverse()
{
  /* the song that plays is remembered by its name */
  std::wstring playing = playingFile();

  std::reverse(entries.begin(), entries.end());

  /* the table of the songs that play in a random order is made again */
  randomTable.clear();

  /* the song that plays is the one it was */
  current = -1;
  for (size_t i = 0; i < entries.size(); i++)
  {
    if (entries[i].file == playing)
    {
      current = (int)i;
      break;
    }
  }
}

/*
  The songs of the list are put in a random order, the same way the
  client of windows puts them in a random order.
*/
void Playlist::shuffle()
{
  std::wstring playing = playingFile();

  for (size_t i = entries.size(); i > 1; i--)
  {
    size_t other = (size_t)Wasabi::Std::random((int)i);
    Entry temp = entries[i - 1];
    entries[i - 1] = entries[other];
    entries[other] = temp;
  }

  /* the table of the songs that play in a random order is made again */
  randomTable.clear();

  current = -1;
  for (size_t i = 0; i < entries.size(); i++)
  {
    if (entries[i].file == playing)
    {
      current = (int)i;
      break;
    }
  }
}

/*
  The place of a song that is not the one that plays, the same way the
  client of windows picks it when the songs play in a random order.
*/
int Playlist::getRandom(int except)
{
  if (entries.size() < 2)
    return (int)entries.size() - 1;

  /* the table is made when it is not there, or when the list changed */
  if ((int)randomTable.size() != (int)entries.size())
    makeRandomTable();

  if (randomTable.empty())
    return (int)entries.size() - 1;

  /*
    The song that plays is not picked again, so the table goes on to the
    next song that is not the one that plays.
  */
  for (int tries = 0; tries < (int)randomTable.size(); tries++)
  {
    if (randomIndex >= (int)randomTable.size())
    {
      /*
        The table is made again when it is over, and the order of the
        songs in it changes as much as the rate of the shuffle says.
      */
      morphRandomTable();
      randomIndex = 0;
    }

    int place = randomTable[randomIndex];
    randomIndex++;

    if (place != except)
      return place;
  }

  return (int)entries.size() - 1;
}

/*
  The table of the songs that play in a random order is made.  Every
  song of the list is in it once, in a random order, the same way the
  client of windows makes it.
*/
int Playlist::getRandomBack()
{
  if (entries.size() < 2)
    return (int)entries.size() - 1;

  /* the table is made when it is not there, or when the list changed */
  if ((int)randomTable.size() != (int)entries.size())
    makeRandomTable();

  if (randomTable.empty())
    return (int)entries.size() - 1;

  /* the table goes back to the song that played before */
  randomIndex--;
  if (randomIndex < 0)
    randomIndex = (int)randomTable.size() - 1;

  return randomTable[randomIndex];
}

/*
  The table of the songs that play in a random order is made.  Every
  song of the list is in it once, in a random order, the same way the
  client of windows makes it.
*/
void Playlist::makeRandomTable()
{
  randomTable.clear();
  randomIndex = 0;

  for (size_t i = 0; i < entries.size(); i++)
    randomTable.push_back((int)i);

  /* the order of the table is put at random */
  for (size_t i = randomTable.size(); i > 1; i--)
  {
    size_t at = (size_t)Wasabi::Std::random((int)i);
    int song = randomTable[i - 1];
    randomTable[i - 1] = randomTable[at];
    randomTable[at] = song;
  }
}

/*
  The table of the songs that play in a random order is made again, and
  the order of the songs in it changes as much as the rate of the shuffle
  says: a slow shuffle changes the order of the songs a little and a fast
  one changes it a lot, the same way the client of windows does it.
*/
void Playlist::morphRandomTable()
{
  int count = (int)randomTable.size();
  if (count < 3)
    return;

  /* the size of the parts of the table that are put at random */
  int window = (count * shuffleMorphRate) / 100;
  if (window < 2)
    window = 2;

  for (int at = 0; at < count - 1; at++)
  {
    int end = at + window;
    if (end > count)
      end = count;

    /* the songs of the part of the table are put at random */
    for (int i = end; i > at + 1; i--)
    {
      int where = at + Wasabi::Std::random(i - at);

      int song = randomTable[i - 1];
      randomTable[i - 1] = randomTable[where];
      randomTable[where] = song;
    }
  }
}

/*
  The name of the file of the song that plays.
*/
std::wstring Playlist::playingFile() const
{
  if (current < 0 || current >= (int)entries.size())
    return L"";

  return entries[current].file;
}

/*
  The file of a song is there when it can be opened.
*/
bool Playlist::fileIsThere(const std::wstring &file)
{
  if (file.empty())
    return false;

  /* the names of the files are in the bytes of UTF-8 */
  std::string name = Utf8FromWide(file);

  FILE *handle = fopen(name.c_str(), "rb");
  if (!handle)
    return false;

  fclose(handle);
  return true;
}

void Playlist::setOffset(int value)
{
  if (value < 0)
    value = 0;
  if (value > (int)entries.size())
    value = (int)entries.size();

  offset = value;
}

/*
  The comparison of the names of the files, the same way the client of
  windows compares them: the letters are compared as if they were all in
  capital letters, and the numbers in the names are compared as numbers
  and not as letters.
*/
static int CompareLogical(const wchar_t *a, const wchar_t *b)
{
  if (!a)
    a = L"";
  if (!b)
    b = L"";

  while (*a)
  {
    if (!*b)
      return 1;

    if (*a >= L'0' && *a <= L'9')
    {
      if (*b < L'0' || *b > L'9')
        return -1;

      /* the numbers are compared as numbers */
      long numberA = 0;
      long numberB = 0;

      while (*a >= L'0' && *a <= L'9')
      {
        numberA = numberA * 10 + (*a - L'0');
        a++;
      }

      while (*b >= L'0' && *b <= L'9')
      {
        numberB = numberB * 10 + (*b - L'0');
        b++;
      }

      if (numberA != numberB)
        return numberA < numberB ? -1 : 1;

      continue;
    }

    if (*b >= L'0' && *b <= L'9')
      return 1;

    /* the letters are compared as if they were in capital letters */
    wchar_t upA = (*a >= L'a' && *a <= L'z') ? (wchar_t)(*a - L'a' + L'A') : *a;
    wchar_t upB = (*b >= L'a' && *b <= L'z') ? (wchar_t)(*b - L'a' + L'A') : *b;

    if (upA != upB)
      return upA < upB ? -1 : 1;

    a++;
    b++;
  }

  return *b ? -1 : 0;
}

/* the name of the file without the way to it */
static std::wstring FileNameOf(const std::wstring &file)
{
  size_t at = file.find_last_of(L"/\\");
  if (at == std::wstring::npos)
    return file;

  return file.substr(at + 1);
}

/* the way to the file, without the name of it */
static std::wstring DirectoryOf(const std::wstring &file)
{
  size_t at = file.find_last_of(L"/\\");
  if (at == std::wstring::npos)
    return L"";

  return file.substr(0, at + 1);
}

/*
  The songs of the list are put in order, the same way the client of
  windows puts them in order: by the name of the song, by the length of
  it or by the name of the file.  The song that plays stays the one it
  was.
*/
void Playlist::sort(int what, bool reverse)
{
  if (entries.size() < 2)
    return;

  /* the song that plays is remembered by its name */
  std::wstring playing;
  if (current >= 0 && current < (int)entries.size())
    playing = entries[current].file;

  std::stable_sort(entries.begin(), entries.end(),
                   [what, reverse](const Entry &a, const Entry &b) {
    int order = 0;

    switch (what)
    {
      case PLAYLIST_SORT_LENGTH:
        order = a.length - b.length;
        break;
      case PLAYLIST_SORT_FILE:
        /* the name of the file without the way to it */
        order = CompareLogical(FileNameOf(a.file).c_str(), FileNameOf(b.file).c_str());
        break;
      case PLAYLIST_SORT_PATH:
      {
        /* the way to the file comes first, and then the name of it */
        int directories = CompareLogical(DirectoryOf(a.file).c_str(),
                                         DirectoryOf(b.file).c_str());
        if (directories != 0)
          order = directories;
        else
          order = CompareLogical(FileNameOf(a.file).c_str(), FileNameOf(b.file).c_str());
        break;
      }
      case PLAYLIST_SORT_ARTIST:
        /* the one who made the song comes first, and then the name of it */
        order = CompareLogical(a.artist.c_str(), b.artist.c_str());
        if (order == 0)
          order = CompareLogical(a.title.c_str(), b.title.c_str());
        break;
      case PLAYLIST_SORT_ALBUM:
        /* the album of the song comes first, and then the name of it */
        order = CompareLogical(a.album.c_str(), b.album.c_str());
        if (order == 0)
          order = CompareLogical(a.title.c_str(), b.title.c_str());
        break;
      case PLAYLIST_SORT_RATING:
        /* the rate of the song comes first, and then the name of it */
        order = a.rating - b.rating;
        if (order == 0)
          order = CompareLogical(a.title.c_str(), b.title.c_str());
        break;
      default:
        order = CompareLogical(a.title.c_str(), b.title.c_str());
        if (order == 0)
          order = CompareLogical(FileNameOf(a.file).c_str(), FileNameOf(b.file).c_str());
        break;
    }

    if (reverse)
      order = -order;

    return order < 0;
  });

  /* the table of the songs that play in a random order is made again */
  randomTable.clear();

  /* the song that plays is the one it was */
  current = -1;
  for (size_t i = 0; i < entries.size(); i++)
  {
    if (entries[i].file == playing)
    {
      current = (int)i;
      break;
    }
  }
}
