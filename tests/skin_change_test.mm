/*
  The test of the change of the skin.

  A skin has a pledit.txt of its own, with the colours of the list of
  the songs in it.  The skin that is built into the player has none, so
  the list of the songs has the colours of the client of windows: the
  background of it is black.

  When the skin is changed, the window of the list of the songs has to
  take the colours of the skin that is in use then, even when it is
  closed when the skin is changed, for it is made of the skin that is in
  use when it is opened.
*/

#import <AppKit/AppKit.h>

#undef MAX
#undef MIN
#undef ABS

#include <bfc/wasabi_std_wnd.h>

#include <stdio.h>
#include <string.h>
#include <wchar.h>
#include <sys/stat.h>

#include <unistd.h>

#include "../Src/Winamp/skin/skin_window.h"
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

/* the window of the list, with the painting of it let out */
class ProbePlaylistWindow : public SkinPlaylistWindow
{
public:
  void PaintInto(SkinDCHandle dc) { paint(dc); }
};

/*
  The colour of the background of the list of the songs, as it is on the
  screen.  The colours are read the way the client of windows reads
  them, with the red last.
*/
static void BackgroundOfList(SkinPlaylistWindow *playlist, int *red, int *green, int *blue)
{
  int width = playlist->getWidth();
  int height = playlist->getHeight();

  SkinDCHandle dc = SkinCreateDCForContext(NULL, width, height);
  SkinBitmapHandle bitmap = SkinCreateCompatibleBitmap(dc, width, height);
  SkinSelectObject(dc, bitmap);

  ProbePlaylistWindow *probe = (ProbePlaylistWindow *)playlist;
  probe->PaintInto(dc);

  SkinColor color = SkinGetPixel(dc, width / 2, height / 2);

  /* the colour is read the way the drawing takes it, with the red last */
  *red = color & 0xFF;
  *green = (color >> 8) & 0xFF;
  *blue = (color >> 16) & 0xFF;

  SkinDeleteObject(bitmap);
  SkinDeleteDC(dc);
}

/*
  Makes a skin that has a pledit.txt of its own, with the colours of the
  list of the songs in it.
*/
static bool MakeSkin(const char *directory)
{
  mkdir(directory, 0755);

  char path[1024];
  snprintf(path, sizeof(path), "%s/pledit.txt", directory);

  FILE *file = fopen(path, "w");
  if (!file)
    return false;

  fputs("[Text]\n"
        "Normal=#00ff00\n"
        "Current=#ffffff\n"
        "NormalBG=#008080\n"
        "SelectedBG=#007070\n"
        "Font=Arial\n", file);

  fclose(file);
  return true;
}

int main(int argc, char **argv)
{
  setvbuf(stdout, NULL, _IONBF, 0);

  const char *builtin = (argc > 1 ? argv[1] : ".");
  const char *skin = (argc > 2 ? argv[2] : "/tmp/winamp-skin-change-test");

  @autoreleasepool
  {
    NSApplication *app = [NSApplication sharedApplication];
    [app setActivationPolicy:NSApplicationActivationPolicyRegular];
    [app finishLaunching];

    if (!MakeSkin(skin))
    {
      printf("FAIL: cannot make the skin of the test\n");
      return 1;
    }

    wchar_t wideBuiltin[1024];
    wchar_t wideSkin[1024];

    size_t at = 0;
    for (; builtin[at] && at < 1023; at++) wideBuiltin[at] = (wchar_t)(unsigned char)builtin[at];
    wideBuiltin[at] = 0;

    at = 0;
    for (; skin[at] && at < 1023; at++) wideSkin[at] = (wchar_t)(unsigned char)skin[at];
    wideSkin[at] = 0;

    SkinWindow window;
    if (!window.create(wideSkin, wideBuiltin))
    {
      printf("FAIL: cannot make the window of the player\n");
      return 1;
    }

    /* the window of the list is open, and it has the colours of the skin */
    window.openPlaylist();

    SkinPlaylistWindow *playlist = window.getPlaylistWindow();
    if (!playlist || !playlist->hwnd)
    {
      printf("FAIL: cannot make the window of the list of the songs\n");
      return 1;
    }

    int red = 0, green = 0, blue = 0;
    BackgroundOfList(playlist, &red, &green, &blue);
    printf("the background of the list is: %d, %d, %d\n", red, green, blue);
    Check(red == 0 && green == 0x80 && blue == 0x80,
          "the list of the songs has the background of the skin that is in use");

    /* the window of the list is closed, and the skin is changed */
    window.closePlaylist();

    if (!window.loadSkin(wideBuiltin))
    {
      printf("FAIL: the skin of the player cannot be changed\n");
      return 1;
    }

    /* the window of the list is opened again, and it has the colours of
       the skin that is in use now */
    window.openPlaylist();

    playlist = window.getPlaylistWindow();
    if (!playlist || !playlist->hwnd)
    {
      printf("FAIL: cannot make the window of the list of the songs again\n");
      return 1;
    }

    BackgroundOfList(playlist, &red, &green, &blue);
    Check(red == 0 && green == 0 && blue == 0,
          "the list of the songs has the background of the skin that is in use now");

    unlink(skin);
    rmdir(skin);

    if (g_failures)
    {
      printf("FAIL: %d of the checks of the change of the skin are not right\n", g_failures);
      return 1;
    }

    printf("OK\n");
  }
  return 0;
}
