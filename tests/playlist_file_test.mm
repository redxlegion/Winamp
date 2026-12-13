/*
  Checks the files of the list of the songs.

  The list of the songs is written in a file and read out of it, and the
  names of the songs and the ways to them are in UTF-8, for the files of
  macOS are in it.  The files of the old times are in the latin alphabet
  of one byte, and they are read as well.
*/

#include <stdio.h>
#include <string.h>
#include <wchar.h>

#include <unistd.h>

#include "../Src/Winamp/playback/playlist.h"
#include "../Src/Winamp/text.h"
#include "../Src/Winamp/skin/skin_playlist_window.h"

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

/* the way to a song with letters that are not of the latin alphabet */
static const wchar_t *kSong = L"/music/Bj\u00F6rk/H\u00E9llo.mp3";

/*
  The list of the songs is written in a file and read out of it.
*/
static void CheckRoundTrip(const char *path, const char *what)
{
  Playlist playlist;
  playlist.addFile(kSong);
  playlist.setInfo(0, L"The Song \u00E4\u00F6\u00FC", 123);

  SkinPlaylistWindow window;
  window.setPlaylist(&playlist);

  bool saved = window.saveToFile(WideFromUtf8(path).c_str());
  Check(saved, what);

  Playlist read;
  SkinPlaylistWindow other;
  other.setPlaylist(&read);

  bool loaded = other.loadFromFile(WideFromUtf8(path).c_str());
  Check(loaded, "the list of the songs is read out of the file of it");

  Check(read.getCount() == 1, "the list of the songs has the song in it");
  if (read.getCount() != 1)
    return;

  Check(wcscmp(read.getFile(0), kSong) == 0,
        "the way to the song is the same after it is written and read");
  Check(strcmp(Utf8FromWide(read.getFile(0)).c_str(),
               "/music/Bj\xc3\xb6rk/H\xc3\xa9llo.mp3") == 0,
        "the way to the song is in UTF-8");
  Check(wcscmp(read.getTitle(0), L"The Song \u00E4\u00F6\u00FC") == 0,
        "the name of the song is the same after it is written and read");
  Check(read.getLength(0) == 123,
        "the time of the song is the same after it is written and read");

  unlink(path);
}

int main()
{
  /* the list of the songs is written in the long way of it */
  CheckRoundTrip("/tmp/winamp-playlist-test.m3u",
                 "the list of the songs is written in a file of the long way of it");

  /* the list of the songs is written in the way of the client of windows */
  CheckRoundTrip("/tmp/winamp-playlist-test.pls",
                 "the list of the songs is written in a file of the client of windows");

  /* a file of the list of the songs in the latin alphabet of one byte is
     read as well */
  {
    const char *path = "/tmp/winamp-playlist-test-latin.m3u";
    FILE *file = fopen(path, "wb");
    if (file)
    {
      fprintf(file, "#EXTM3U\n#EXTINF:123,Bj\xf6rk\n/music/Bj\xf6rk.mp3\n");
      fclose(file);
    }

    Playlist read;
    SkinPlaylistWindow window;
    window.setPlaylist(&read);

    Check(window.loadFromFile(WideFromUtf8(path).c_str()),
          "a file of the list of the songs in the latin alphabet is read");
    Check(read.getCount() == 1,
          "the list of the songs in the latin alphabet has the song in it");
    if (read.getCount() == 1)
    {
      Check(strcmp(Utf8FromWide(read.getFile(0)).c_str(), "/music/Bj\xc3\xb6rk.mp3") == 0,
            "the way to the song in the latin alphabet is in UTF-8");
      Check(strcmp(Utf8FromWide(read.getTitle(0)).c_str(), "Bj\xc3\xb6rk") == 0,
            "the name of the song in the latin alphabet is in UTF-8");
    }

    unlink(path);
  }

  printf("%s\n", g_failures ? "FAIL" : "OK");
  return g_failures ? 1 : 0;
}
