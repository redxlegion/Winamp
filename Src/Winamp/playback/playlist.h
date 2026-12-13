/*
  The list of the songs of the player.

  The list holds the songs, the one that plays, the ones that are chosen
  and the place of the list that the playlist window shows.  The window
  itself only reads it and changes the choices.
*/

#ifndef NULLSOFT_WINAMP_PLAYLIST_H
#define NULLSOFT_WINAMP_PLAYLIST_H

#include <string>
#include <vector>

/* the ways the songs of the list can be put in order */
#define PLAYLIST_SORT_TITLE  0
#define PLAYLIST_SORT_LENGTH 1
#define PLAYLIST_SORT_FILE   2
#define PLAYLIST_SORT_PATH   3
#define PLAYLIST_SORT_ARTIST 4
#define PLAYLIST_SORT_ALBUM  5
#define PLAYLIST_SORT_RATING 6

class Playlist
{
public:
  Playlist();

  /* the songs of the list */
  int getCount() const { return (int)entries.size(); }
  const wchar_t *getFile(int index) const;

  /* the name of a song and how long it is */
  const wchar_t *getTitle(int index) const;
  int getLength(int index) const;

  /* the name of a song comes out of the name of the file */
  static void titleFromFile(const wchar_t *file, wchar_t *title, int maxCharacters);

  /* a song goes into the list */
  void addFile(const wchar_t *file);

  /*
    A song goes into the list at the place of it, the same way the
    client of windows does it when the files are dropped on the window
    of the list of the songs.
  */
  void addFileAt(int index, const wchar_t *file);

  void clear();

  /* the songs that are chosen are taken out of the list */
  void removeSelected();
  int remove(int index);

  /*
    A song goes from one place of the list to another, the same way the
    client of windows moves it when it is taken with the mouse.
  */
  void move(int from, int to);

  /*
    Two songs of the list are put in each other's places, the same way
    the client of windows puts them in each other's places.
  */
  void swap(int a, int b);

  /* what the plugins of the player know about the songs */
  void setInfo(int index, const wchar_t *title, int length);

  /*
    The names of a song are kept in the list, for the list can be put in
    order by them, the same way the client of windows does it.  The rate
    that is given to the song is kept with them.
  */
  void setNames(int index, const wchar_t *artist, const wchar_t *album, int rating);
  const wchar_t *getArtist(int index) const;
  const wchar_t *getAlbum(int index) const;
  int getRating(int index) const;

  /*
    The file of a song is changed, and the name of the song comes out of
    the new file, the same way the client of windows does it when the
    name of a song of the list is changed.
  */
  void setFile(int index, const wchar_t *file, const wchar_t *title, int length);

  /* the song that plays */
  int getCurrent() const { return current; }
  void setCurrent(int index) { current = index; }

  /* the songs that are chosen */
  bool isSelected(int index) const;
  void select(int index, bool add);
  void setSelected(int index, bool value);
  void selectAll();
  void selectNone();
  void selectInvert();
  void toggle(int index);
  int getSelectedCount() const;

  /*
    The songs that are chosen are taken out of the list, and the rest
    stays, the same way the client of windows crops the list.
  */
  void cropSelected();

  /* the songs whose file is not there are taken out of the list */
  int removeMissing();

  /*
    The songs that are in the list more than once are taken out of it, the
    same way the client of windows takes them out.
  */
  int removeDuplicates();

  /*
    The songs that are chosen are moved up or down in the list, the same
    way the client of windows moves them with the menu of the list.  The
    places are the ones the songs go: a negative one is up, a positive
    one is down.
  */
  void moveSelected(int places);

  /* the list of the songs is put in the other order */
  void reverse();
  void shuffle();

  /*
    The rate of the shuffle: the order of the songs changes a little when
    it is slow and a lot when it is fast, the same way the client of
    windows does it.
  */
  void setShuffleMorphRate(int value) { shuffleMorphRate = value; }
  int getShuffleMorphRate() const { return shuffleMorphRate; }

  /*
    The place of a song that is not the one that plays, the same way the
    client of windows picks it when the songs play in a random order.

    The songs play in the order of a table that is made when the shuffle
    is turned on, so that every song of the list plays once before any
    of them plays again, the same way the client of windows does it.
  */
  int getRandom(int except);

  /*
    The place of the song that played before the one that plays, the same
    way the client of windows picks it when the songs play in a random
    order.
  */
  int getRandomBack();

  /*
    The songs of the list are put in order, the same way the client of
    windows puts them in order.  The song that plays stays the one it
    was.
  */
  void sort(int what, bool reverse);

private:
  /* the name of the file of the song that plays */
  std::wstring playingFile() const;

  /* the file of a song is there when it can be opened */
  static bool fileIsThere(const std::wstring &file);
  /* the place of the list that the window shows */
  int getOffset() const { return offset; }
  void setOffset(int value);

private:
  struct Entry
  {
    std::wstring file;
    std::wstring title;
    std::wstring artist;
    std::wstring album;
    int length;
    int rating;
    bool selected;
  };

  std::vector<Entry> entries;
  int current;
  int offset;

  /*
    The table of the songs that play in a random order.  It holds every
    song of the list once, in a random order, and it is made again when
    the list changes.
  */
  std::vector<int> randomTable;
  int randomIndex;

  /* the rate of the shuffle of the songs */
  int shuffleMorphRate;

  /* the table is made again when the list changes */
  void makeRandomTable();

  /* the table is made again when it is over, and the order of the songs
     in it changes as much as the rate of the shuffle says */
  void morphRandomTable();
};

#endif
