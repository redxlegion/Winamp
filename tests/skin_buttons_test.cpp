/*
  Checks the drawing of the buttons of the main window of the player.

  The row of the buttons of the transport and the bar of the place in the
  song are made out of pieces of the bitmaps of the skin.  The pieces
  that are not pressed have to come out of the top row of the bitmaps,
  also when another button is pressed, and the same is true of the bar of
  the place in the song.
*/

#include <stdio.h>
#include <string.h>
#include <wchar.h>

#include <unistd.h>

#include "../Src/Winamp/skin/skin.h"

/* the mouse button that is held down */
#define MK_LBUTTON 1

static int g_failures = 0;

/* loads a bitmap out of the directory of the skin */
static SkinBitmapHandle LoadSprite(const wchar_t *directory, const char *name)
{
  wchar_t path[1024];
  int n = 0;

  for (const wchar_t *c = directory; *c && n < 900; c++)
    path[n++] = *c;
  if (n && path[n - 1] != L'/')
    path[n++] = L'/';

  for (const char *c = name; *c && n < 1000; c++)
    path[n++] = (wchar_t)(unsigned char)*c;
  path[n] = 0;

  return SkinLoadBitmapFile(path);
}

/*
  Compares a part of the window with the same part of a bitmap of the
  skin.  The number of the pixels that are different is reported.
*/
static void CheckPart(const char *what, SkinDCHandle window, SkinDCHandle sprite,
                      int dx, int dy, int sx, int sy, int w, int h)
{
  int different = 0;

  for (int y = 0; y < h; y++)
  {
    for (int x = 0; x < w; x++)
    {
      if (SkinGetPixel(window, dx + x, dy + y) != SkinGetPixel(sprite, sx + x, sy + y))
        different++;
    }
  }

  if (different)
  {
    printf("FAIL: %s: %d of %d pixels are in the wrong place\n", what, different, w * h);
    g_failures++;
  }
  else
  {
    printf("ok: %s\n", what);
  }
}

int main(int argc, char **argv)
{
  const char *dir = (argc > 1 ? argv[1] : ".");

  wchar_t directory[1024];
  int n = 0;
  for (; dir[n] && n < 1000; n++)
    directory[n] = (wchar_t)(unsigned char)dir[n];
  directory[n] = 0;

  SkinBitmapHandle g_buttons = LoadSprite(directory, "cbuttons.bmp");
  SkinBitmapHandle g_position = LoadSprite(directory, "posbar.bmp");

  if (!g_buttons || !g_position)
  {
    printf("FAIL: cannot load the bitmaps of the skin of %s\n", dir);
    return 1;
  }

  SkinRenderer skin;
  if (!skin.load(directory, directory))
  {
    printf("FAIL: cannot load the skin of %s\n", dir);
    return 1;
  }

  SkinState *state = skin.getState();
  state->volume = 0;
  state->balance = 0;
  state->position = 0;
  state->shuffle = 0;
  state->repeat = 0;
  state->eqOpen = 0;
  state->plOpen = 0;

  skin.refresh();

  SkinDCHandle window = SkinCreateDCForContext(nullptr, SKIN_WINDOW_WIDTH, SKIN_WINDOW_HEIGHT);
  if (!window)
  {
    printf("FAIL: cannot make the context of the window\n");
    return 1;
  }

  SkinDCHandle dcButtons = SkinCreateCompatibleDC(0);
  SkinDCHandle dcPosition = SkinCreateCompatibleDC(0);
  SkinSelectObject(dcButtons, g_buttons);
  SkinSelectObject(dcPosition, g_position);

  /*
    The row of the buttons of the transport comes out of the bitmap of the
    buttons at the place 16, 88.  Every button is 23 pixels wide, and the
    buttons that are pressed come out of the lower row of the bitmap.
  */

  /* nothing is pressed */
  skin.paint(window);
  CheckPart("the row of the buttons of the transport", window, dcButtons, 16, 88, 0, 0, 114, 18);

  /* the mouse goes down on the button of the song before */
  skin.mouseEvent(25, 95, 1, MK_LBUTTON);
  skin.paint(window);

  /* the button that is pressed comes out of the lower row */
  CheckPart("the button that is pressed", window, dcButtons, 16, 88, 0, 18, 23, 18);
  /* the buttons that are not pressed come out of the top row */
  CheckPart("the buttons that are not pressed", window, dcButtons, 16 + 23, 88, 23, 0, 114 - 23, 18);

  /* the mouse goes to the button of the next song, still held down */
  skin.mouseEvent(118, 95, 0, MK_LBUTTON);
  skin.paint(window);

  CheckPart("the button of the next song is pressed", window, dcButtons, 16 + 92, 88, 92, 18, 22, 18);
  CheckPart("the buttons before it are not pressed", window, dcButtons, 16, 88, 0, 0, 92, 18);

  /* the mouse leaves the row: the buttons go back */
  skin.mouseEvent(200, 40, 0, MK_LBUTTON);
  skin.paint(window);
  CheckPart("the row of the buttons comes back", window, dcButtons, 16, 88, 0, 0, 114, 18);

  /* the mouse comes up: the buttons go back too */
  skin.mouseEvent(118, 95, 1, MK_LBUTTON);
  skin.mouseEvent(118, 95, -1, 0);
  skin.paint(window);
  CheckPart("the row of the buttons comes back after the click", window, dcButtons, 16, 88, 0, 0, 114, 18);

  /*
    The bar of the place in the song comes out of the bitmap of the bar:
    the part that is behind the handle out of the left of it, the handle
    out of the place 248 and the part that is still to come out of the
    right of the handle.
  */
  state->position = 128;
  skin.refresh();
  skin.paint(window);

  int position = (128 * (248 - 29)) / 256;
  CheckPart("the bar of the song behind the handle", window, dcPosition, 16, 72, 0, 0, position, 10);
  CheckPart("the handle of the bar of the song", window, dcPosition, 16 + position, 72, 248, 0, 29, 10);
  CheckPart("the bar of the song after the handle", window, dcPosition,
            16 + position + 29, 72, position + 29, 0, 248 - 29 - position, 10);

  /* the handle is drawn pressed while the bar is dragged */
  skin.mouseEvent(16 + position + 14, 77, 1, MK_LBUTTON);
  skin.mouseEvent(16 + position + 14, 77, 0, MK_LBUTTON);
  skin.paint(window);

  /* the drag takes the handle with it, so its place has moved */
  int dragged = (state->position * (248 - 29)) / 256;
  CheckPart("the handle of the bar of the song is pressed", window, dcPosition,
            16 + dragged, 72, 278, 0, 29, 10);
  skin.mouseEvent(16 + position + 14, 77, -1, 0);

  /*
    The name of the song is written in the place of the title of the
    window.  When it is too long for the place, it scrolls.
  */
  {
    wchar_t longTitle[512];
    wcscpy(longTitle, L"A Song Of The Player That Goes On And On And Never Ends At All");
    wcscpy(state->songTitle, longTitle);

    skin.refresh();
    skin.paint(window);

    /* the name is taken into a picture */
    SkinDCHandle before = SkinCreateCompatibleDC(0);
    SkinBitmapHandle canvas = SkinCreateCompatibleBitmap(before, 154, 6);
    SkinSelectObject(before, canvas);
    SkinBitBlt(before, 0, 0, 154, 6, window, 111, 27, SRCCOPY);

    /* the name scrolls a little */
    skin.advanceSongScroll();
    skin.advanceSongScroll();
    skin.refresh();
    skin.paint(window);

    int different = 0;
    for (int y = 0; y < 6; y++)
    {
      for (int x = 0; x < 154; x++)
      {
        if (SkinGetPixel(before, x, y) != SkinGetPixel(window, 111 + x, 27 + y))
          different++;
      }
    }

    if (!different)
    {
      printf("FAIL: the name of the song does not scroll\n");
      g_failures++;
    }
    else
    {
      printf("ok: the name of the song scrolls\n");
    }
  }

  /*
    A window that is rolled up into a bar shows the name of the song in
    the little display of it, and the name scrolls there.
  */
  {
    wcscpy(state->songTitle, L"A Song Of The Player That Goes On And On And Never Ends At All");
    state->windowShade = 1;

    skin.refresh();
    skin.paint(window);

    /* the name is in the display of the bar */
    int letters = 0;
    for (int y = 4; y < 10; y++)
    {
      for (int x = 105; x < 144; x++)
      {
        SkinColor color = SkinGetPixel(window, x, y);
        int green = (int)((color >> 8) & 0xFF);
        if (green > 100)
          letters++;
      }
    }

    if (!letters)
    {
      printf("FAIL: the name of the song is not in the bar of the window\n");
      g_failures++;
    }
    else
    {
      printf("ok: the name of the song is in the bar of the window\n");
    }

    /* the name scrolls in the display of the bar */
    SkinDCHandle before = SkinCreateDCForContext(nullptr, SKIN_WINDOW_WIDTH, 14);
    skin.paint(before);

    usleep(300000);
    skin.advanceSongScroll();
    skin.refresh();
    skin.paint(window);

    int different = 0;
    for (int y = 4; y < 10; y++)
    {
      for (int x = 105; x < 144; x++)
      {
        if (SkinGetPixel(before, x, y) != SkinGetPixel(window, x, y))
          different++;
      }
    }

    if (!different)
    {
      printf("FAIL: the name of the song does not scroll in the bar of the window\n");
      g_failures++;
    }
    else
    {
      printf("ok: the name of the song scrolls in the bar of the window\n");
    }

    state->windowShade = 0;
  }

  printf("%s\n", g_failures ? "FAIL" : "OK");
  return g_failures ? 1 : 0;
}
