/*
  Checks the bookmarks of the player.

  The bookmarks are the songs that are kept for later.  They are in a
  file of text, and the way to the song and its name come one after the
  other in it.
*/

#include <stdio.h>
#include <string.h>
#include <wchar.h>

#include <sys/stat.h>
#include <unistd.h>

#include "../Src/Winamp/playback/bookmarks.h"

static int g_failures = 0;

static void Check(bool condition, const char *what)
{
  if (condition)
    printf("ok: %s\n", what);
  else
  {
    printf("FAIL: %s\n", what);
    g_failures++;
  }
}

int main()
{
  const char *directory = "/tmp/winamp-bookmarks-test";

  /* the file of the bookmarks is in the directory of the settings */
  mkdir(directory, 0755);

  Bookmarks bookmarks;
  bookmarks.setDirectory(L"/tmp/winamp-bookmarks-test");

  /* the file of the bookmarks has the name the client of windows gives it */
  Check(bookmarks.getPath() == L"/tmp/winamp-bookmarks-test/Winamp.bm",
        "the file of the bookmarks has the name the client of windows gives it");

  /* there are no bookmarks at first */
  Check(bookmarks.list().empty(),
        "there are no bookmarks when there is no file of them");

  /* a song is put in the list of the bookmarks */
  Check(bookmarks.add(L"/tmp/the song.mp3", L"The Name Of The Song"),
        "a song is put in the list of the bookmarks");

  std::vector<Bookmark> entries = bookmarks.list();
  Check(entries.size() == 1,
        "the song is in the list of the bookmarks");
  Check(entries.size() == 1 && entries[0].file == L"/tmp/the song.mp3",
        "the way to the song is kept in the bookmark");
  Check(entries.size() == 1 && entries[0].title == L"The Name Of The Song",
        "the name of the song is kept in the bookmark");

  /* another song is put in the list of the bookmarks */
  Check(bookmarks.add(L"/tmp/the other song.mp3", L"The Name Of The Other Song"),
        "another song is put in the list of the bookmarks");

  entries = bookmarks.list();
  Check(entries.size() == 2,
        "the songs are in the list of the bookmarks");

  /* a bookmark is taken out of the list */
  Check(bookmarks.remove(0),
        "a bookmark is taken out of the list");

  entries = bookmarks.list();
  Check(entries.size() == 1,
        "the bookmark that is taken out is not in the list any more");
  Check(entries.size() == 1 && entries[0].title == L"The Name Of The Other Song",
        "the other bookmark is still in the list");

  /* all the bookmarks are taken out */
  Check(bookmarks.clear(),
        "all the bookmarks are taken out of the list");
  Check(bookmarks.list().empty(),
        "there are no bookmarks after they are all taken out");

  /* a song without a name is not put in the list */
  Check(!bookmarks.add(L"/tmp/the song.mp3", L""),
        "a song without a name is not put in the list of the bookmarks");
  Check(!bookmarks.add(L"", L"The Name Of The Song"),
        "a song without a way to it is not put in the list of the bookmarks");

  /* the file of the bookmarks is taken out */
  unlink("/tmp/winamp-bookmarks-test/Winamp.bm");
  rmdir(directory);

  printf("%s\n", g_failures ? "FAIL" : "OK");
  return g_failures ? 1 : 0;
}
