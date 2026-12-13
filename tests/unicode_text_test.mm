/*
  Checks that the names of the songs with letters that are not of the
  latin alphabet in them are written.

  The names of the songs are wide, and the wide functions of the printf
  of the system on macOS turn the wide strings into the letters of the
  locale, and they fail when they are not of it.  The names of the songs
  were not written at all because of it.

  The test writes the name of a song with letters in it in the window of
  the player and in the window of the list of the songs, and looks at the
  pixels that come out of it: the letters have to be there.
*/

#include <stdio.h>
#include <string.h>
#include <wchar.h>

#include <CoreGraphics/CoreGraphics.h>

#include "../Src/Winamp/playback/playlist.h"
#include "../Src/Winamp/playback/playback.h"
#include "../Src/Winamp/skin/skin.h"
#include "../Src/Winamp/skin/skin_playlist_window.h"

static int g_failures = 0;

static void Check(bool ok, const char *what)
{
  if (ok)
  {
    printf("ok: %s\n", what);
  }
  else
  {
    printf("FAIL: %s\n", what);
    g_failures++;
  }
}

/*
  The number of the pixels of the place that are not of the colour of the
  background of it.
*/
static int LettersInPlace(SkinDCHandle dc, int left, int top, int right, int bottom)
{
  int letters = 0;

  for (int y = top; y < bottom; y++)
  {
    for (int x = left; x < right; x++)
    {
      SkinColor color = SkinGetPixel(dc, x, y);

      /* the background of the place of the name is black */
      if ((color & 0xFFFFFF) != 0)
        letters++;
    }
  }

  return letters;
}

/*
  The window of the list of the songs, with the drawing of it let out.
*/
class TestPlaylistWindow : public SkinPlaylistWindow
{
public:
  void draw(SkinDCHandle dc) { paint(dc); }
};

int main(int argc, char **argv)
{
  @autoreleasepool
  {
    const char *skinDir = (argc > 1 ? argv[1] : ".");

    /* the path of the directory as wide characters */
    wchar_t wide[1024];
    size_t at = 0;
    for (; skinDir[at] && at < sizeof(wide) - 1; at++)
      wide[at] = (wchar_t)(unsigned char)skinDir[at];
    wide[at] = 0;

    SkinRenderer renderer;
    if (!renderer.load(wide, wide))
    {
      printf("FAIL: cannot load the skin of %s\n", skinDir);
      return 1;
    }

    /*
      The name of the song has letters in it that are not of the latin
      alphabet.  The length of the song is there too, for the name of the
      song is written with it.
    */
    SkinState *state = renderer.getState();
    wcscpy(state->songTitle, L"\u65E5\u672C\u8A9E\u306E\u66F2");
    state->songLength = 125;
    renderer.refresh();

    SkinDCHandle dc = SkinCreateDCForContext(nullptr, SKIN_WINDOW_WIDTH, SKIN_WINDOW_HEIGHT);
    if (!dc)
    {
      printf("FAIL: cannot make the context\n");
      return 1;
    }
    renderer.paint(dc);

    int letters = LettersInPlace(dc, 111, 24, 265, 37);
    printf("the letters of the name of the song: %d\n", letters);
    Check(letters > 0, "the name of the song is written in the window of the player");
    SkinDeleteDC(dc);

    /*
      The same name is written in the list of the songs.
    */
    Playlist playlist;
    playlist.addFile(L"/music/\u65E5\u672C\u8A9E\u306E\u66F2.flac");
    playlist.setInfo(0, L"\u65E5\u672C\u8A9E\u306E\u66F2 \u2013 \u00DCber caf\u00E9", 123);

    /* the numbers of the songs are written in front of their names */
    Playback playback;
    playback.setShowNumbers(true);

    TestPlaylistWindow window;
    if (!window.load(wide, wide))
    {
      printf("FAIL: cannot load the skin of the list of the songs\n");
      return 1;
    }
    window.setRenderer(&renderer);
    window.setPlaylist(&playlist);
    window.setPlayback(&playback);

    SkinDCHandle listDC = SkinCreateDCForContext(nullptr, 275, 116);
    if (!listDC)
    {
      printf("FAIL: cannot make the context of the list of the songs\n");
      return 1;
    }
    window.draw(listDC);

    letters = LettersInPlace(listDC, 12, 22, 226, 35);
    printf("the letters of the name of the song in the list: %d\n", letters);
    Check(letters > 0, "the name of the song is written in the list of the songs");
    SkinDeleteDC(listDC);

    return g_failures ? 1 : 0;
  }
}
