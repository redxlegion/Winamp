/*
  Checks the drawing of the classic skin against the bitmaps of the skin.

  The renderer puts the pieces of the skin into the window at the places
  that the desktop client of windows uses.  This test takes the window
  that the renderer draws and compares it with the bitmaps of the skin,
  piece by piece, so that a piece that is put in the wrong place is
  caught.
*/

#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <wchar.h>

#include "../Src/Winamp/skin/skin.h"

/* the bitmaps of the skin that the test looks at */
static SkinBitmapHandle g_main;
static SkinBitmapHandle g_titleBar;
static SkinBitmapHandle g_text;
static SkinBitmapHandle g_numbers;
static SkinBitmapHandle g_buttons;
static SkinBitmapHandle g_playPause;
static SkinBitmapHandle g_shuffleRepeat;
static SkinBitmapHandle g_monoStereo;
static SkinBitmapHandle g_volume;
static SkinBitmapHandle g_balance;
static SkinBitmapHandle g_position;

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
      SkinColor inWindow = SkinGetPixel(window, dx + x, dy + y);
      SkinColor inSprite = SkinGetPixel(sprite, sx + x, sy + y);
      if (inWindow != inSprite)
        different++;
    }
  }

  if (different)
  {
    printf("FAIL: %s: %d of %d pixels are in the wrong place\n",
           what, different, w * h);
    g_failures++;
  }
  else
  {
    printf("ok: %s\n", what);
  }
}

int main(int argc, char **argv)
{
  wchar_t directory[1024];
  const char *dir = (argc > 1 ? argv[1] : ".");

  int n = 0;
  for (; dir[n] && n < 1000; n++)
    directory[n] = (wchar_t)(unsigned char)dir[n];
  directory[n] = 0;

  g_main = LoadSprite(directory, "main.bmp");
  g_titleBar = LoadSprite(directory, "titlebar.bmp");
  g_text = LoadSprite(directory, "text.bmp");
  g_numbers = LoadSprite(directory, "numbers.bmp");
  g_buttons = LoadSprite(directory, "cbuttons.bmp");
  g_playPause = LoadSprite(directory, "playpaus.bmp");
  g_shuffleRepeat = LoadSprite(directory, "shufrep.bmp");
  g_monoStereo = LoadSprite(directory, "monoster.bmp");
  g_volume = LoadSprite(directory, "volume.bmp");
  g_balance = LoadSprite(directory, "balance.bmp");
  g_position = LoadSprite(directory, "posbar.bmp");

  if (!g_main || !g_titleBar || !g_text || !g_numbers || !g_buttons ||
      !g_playPause || !g_shuffleRepeat || !g_monoStereo || !g_volume ||
      !g_balance || !g_position)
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

  /*
    The player is in a state where nothing is switched on, so that every
    piece of the window is in the state that the bitmaps of the skin have.
  */
  SkinState *state = skin.getState();
  state->volume = 0;
  state->balance = 0;
  state->position = 0;
  state->shuffle = 0;
  state->repeat = 0;
  state->eqOpen = 0;
  state->plOpen = 0;
  state->monoStereo = 0;
  state->playState = 0;
  state->minutes = 0;
  state->seconds = 0;
  state->bitrate = -1;
  state->mixrate = -1;
  wcscpy(state->songTitle, L"");

  skin.refresh();

  SkinDCHandle window = SkinCreateDCForContext(NULL, SKIN_WINDOW_WIDTH, SKIN_WINDOW_HEIGHT);
  if (!window)
  {
    printf("FAIL: cannot make the context of the window\n");
    return 1;
  }

  skin.paint(window);

  /* the contexts of the bitmaps of the skin, for the comparison */
  SkinDCHandle dcMain = SkinCreateCompatibleDC(0);
  SkinDCHandle dcTitle = SkinCreateCompatibleDC(0);
  SkinDCHandle dcText = SkinCreateCompatibleDC(0);
  SkinDCHandle dcNumbers = SkinCreateCompatibleDC(0);
  SkinDCHandle dcButtons = SkinCreateCompatibleDC(0);
  SkinDCHandle dcShuffle = SkinCreateCompatibleDC(0);
  SkinDCHandle dcMono = SkinCreateCompatibleDC(0);
  SkinDCHandle dcVolume = SkinCreateCompatibleDC(0);
  SkinDCHandle dcBalance = SkinCreateCompatibleDC(0);
  SkinDCHandle dcPosition = SkinCreateCompatibleDC(0);

  SkinSelectObject(dcMain, g_main);
  SkinSelectObject(dcTitle, g_titleBar);
  SkinSelectObject(dcText, g_text);
  SkinSelectObject(dcNumbers, g_numbers);
  SkinSelectObject(dcButtons, g_buttons);
  SkinSelectObject(dcShuffle, g_shuffleRepeat);
  SkinSelectObject(dcMono, g_monoStereo);
  SkinSelectObject(dcVolume, g_volume);
  SkinSelectObject(dcBalance, g_balance);
  SkinSelectObject(dcPosition, g_position);

  /*
    The places of the pieces are the ones of the desktop client:
    the title bar comes out of the bitmap of the title bar at the place
    27, the buttons of the transport out of the bitmap of the buttons at
    the place 16, 88, and so on.
  */

  /*
    The background of the window is the bitmap of the skin.  The part of
    it that no piece of the window is drawn on top of has to be the same.
  */
  {
    int different = 0;
    int total = 0;

    for (int y = 0; y < SKIN_WINDOW_HEIGHT; y++)
    {
      for (int x = 0; x < SKIN_WINDOW_WIDTH; x++)
      {
        /* the pieces of the window that are drawn over the background */
        if (y < 14) continue;                                  /* the title bar */
        if (y >= 24 && y < 37 && x >= 111 && x < 265) continue; /* the name of the song */
        if (y >= 26 && y < 39 && x >= 36 && x < 99) continue;   /* the time */
        if (y >= 41 && y < 53 && x >= 212 && x < 268) continue; /* mono and stereo */
        if (y >= 43 && y < 49 && x >= 111 && x < 176) continue; /* the bitrate */
        if (y >= 57 && y < 70 && x >= 107 && x < 215) continue; /* volume and balance */
        if (y >= 58 && y < 70 && x >= 219 && x < 265) continue; /* equalizer and playlist */
        if (y >= 72 && y < 82 && x >= 16 && x < 264) continue;  /* the place of the song */
        if (y >= 88 && y < 107 && x >= 16 && x < 130) continue; /* the transport */
        if (y >= 89 && y < 105 && x >= 136 && x < 159) continue; /* the button of the files */
        if (y >= 89 && y < 104 && x >= 164 && x < 238) continue; /* shuffle and repeat */
        if (y >= 22 && y < 65 && x >= 10 && x < 18) continue;   /* the clutter bar */

        total++;
        if (SkinGetPixel(window, x, y) != SkinGetPixel(dcMain, x, y))
          different++;
      }
    }

    if (different)
    {
      printf("FAIL: the background of the window: %d of %d pixels are not the bitmap of the skin\n",
             different, total);
      g_failures++;
    }
    else
    {
      printf("ok: the background of the window\n");
    }
  }

  /*
    The rows of the bitmaps of the skins are turned around when they are
    read, so the place of the grid of the visualiser is checked here: it
    has to be where the client of windows puts it, above the place of the
    song.
  */
  {
    int lowest = -1;
    int highest = -1;
    int total = 0;

    for (int y = 0; y < SKIN_WINDOW_HEIGHT; y++)
    {
      for (int x = 0; x < SKIN_WINDOW_WIDTH; x++)
      {
        SkinColor color = SkinGetPixel(dcMain, x, y);
        int red = (int)(color & 0xFF);
        int green = (int)((color >> 8) & 0xFF);
        int blue = (int)((color >> 16) & 0xFF);

        if (blue > 120 && green > 100 && red < 100)
        {
          total++;

          if (lowest < 0 || y > lowest)
            lowest = y;
          if (highest < 0 || y < highest)
            highest = y;
        }
      }
    }

    if (total == 0 || lowest > 61 || highest < 43)
    {
      printf("FAIL: the grid of the visualiser is not where the client of windows puts it\n");
      g_failures++;
    }
    else
    {
      printf("ok: the grid of the visualiser is at the place of the client of windows\n");
    }
  }

  /*
    The bar of the title.  The buttons of the title bar are drawn on top
    of it, so the part between them is the one that is compared.
  */
  CheckPart("the bar of the title", window, dcTitle, 30, 0, 57, 0, 210, 14);
  /* the buttons of the title bar */
  CheckPart("the menu button", window, dcTitle, 6, 3, 0, 0, 9, 9);
  CheckPart("the minimize button", window, dcTitle, 244, 3, 9, 0, 9, 9);
  CheckPart("the close button", window, dcTitle, 264, 3, 18, 0, 9, 9);
  CheckPart("the shade button", window, dcTitle, 254, 3, 0, 18, 9, 9);

  /* the row of the buttons of the transport */
  CheckPart("the buttons of the transport", window, dcButtons, 16, 88, 0, 0, 114, 18);

  /* the bar of the place of the song, with the handle on the left */
  CheckPart("the handle of the bar of the song", window, dcPosition, 16, 72, 248, 0, 29, 10);

  /* the bar of the volume, with the handle on the left */
  CheckPart("the bar of the volume", window, dcVolume, 122, 57, 15, 0, 53, 13);
  CheckPart("the handle of the bar of the volume", window, dcVolume, 107, 58, 15, 422, 14, 11);

  /* the bar of the balance, with the handle in the middle */
  CheckPart("the bar of the balance", window, dcBalance, 177, 57, 9, 0, 12, 13);
  CheckPart("the bar of the balance on the right", window, dcBalance, 204, 57, 36, 0, 11, 13);
  CheckPart("the handle of the bar of the balance", window, dcBalance, 189, 58, 15, 422, 14, 11);

  /*
    The switches of the shuffle and of the repeat, both switched off.
    The switch of the repeat is drawn on top of the one of the shuffle,
    the same way the client does it.
  */
  CheckPart("the switch of the shuffle", window, dcShuffle, 164, 89, 28, 0, 46, 15);
  CheckPart("the switch of the repeat", window, dcShuffle, 210, 89, 0, 0, 28, 15);

  /* the switches of the equalizer and of the playlist, both switched off */
  CheckPart("the switch of the equalizer", window, dcShuffle, 219, 58, 0, 61, 23, 12);
  CheckPart("the switch of the playlist", window, dcShuffle, 242, 58, 23, 61, 23, 12);

  /* the signs of mono and of stereo, both switched off */
  CheckPart("the sign of mono", window, dcMono, 212, 41, 29, 12, 27, 12);
  CheckPart("the sign of stereo", window, dcMono, 239, 41, 0, 12, 29, 12);

  /* the digits of the time, the song is at the start of the hour */
  CheckPart("the tens of the minutes", window, dcNumbers, 48, 26, 0, 0, 9, 13);
  CheckPart("the ones of the minutes", window, dcNumbers, 60, 26, 0, 0, 9, 13);
  CheckPart("the tens of the seconds", window, dcNumbers, 78, 26, 0, 0, 9, 13);
  CheckPart("the ones of the seconds", window, dcNumbers, 90, 26, 0, 0, 9, 13);

  /* the button that opens the files */
  CheckPart("the button that opens the files", window, dcButtons, 136, 89, 114, 0, 22, 16);

  /*
    The icon that shows what the player is doing comes out of the bitmap
    of the skin, the same way the client of windows draws it.
  */
  {
    SkinDCHandle dcPlayPause = SkinCreateCompatibleDC(0);
    SkinSelectObject(dcPlayPause, g_playPause);

    skin.getState()->playState = 1;
    skin.refresh();
    skin.paint(window);

    CheckPart("the icon of the play", window, dcPlayPause, 27, 28, 1, 0, 8, 9);
    CheckPart("the mark of the play", window, dcPlayPause, 24, 28, 36, 0, 3, 9);

    /* the icon of the stop is the one that is drawn when nothing plays */
    skin.getState()->playState = 2;
    skin.refresh();
    skin.paint(window);

    CheckPart("the icon of the stop", window, dcPlayPause, 26, 28, 18, 0, 9, 9);

    skin.getState()->playState = 0;
    skin.refresh();
    skin.paint(window);
  }

  /*
    The analyser of the sound is drawn in the place of the visualiser of
    the client of windows: a bar for every band of the sound, with the
    green of the palette of the client at the bottom of it and the red at
    the top.
  */
  {
    SkinState *state = skin.getState();
    memset(state->spectrum, 0, sizeof(state->spectrum));

    /* the first bar of the analyser is full, the others are not */
    for (int i = 0; i < 4; i++)
      state->spectrum[i] = 255;

    skin.refresh();
    skin.paint(window);

    /* the colours of the palette of the client of windows */
    SkinColor green = 0xFF088418;
    SkinColor red = 0xFF1029CE;

    Check(SkinGetPixel(window, 24, 58) == green,
          "the analyser of the sound is drawn in the place of the visualiser");
    Check(SkinGetPixel(window, 24, 44) == red,
          "the bar of the analyser is red at the top of it");
    Check(SkinGetPixel(window, 27, 58) == SkinGetPixel(dcMain, 27, 58),
          "the analyser of the sound only draws the bars that have sound");
  }

  /*
    The colours of the analyser of the sound come out of the viscolor.txt
    of the skin, the same way the client of windows reads them.  The
    colours that are not in the file keep the ones of the client.
  */
  {
    const char *directory = "/tmp/winamp-viscolor-skin";
    mkdir(directory, 0755);

    char path[1024];
    snprintf(path, sizeof(path), "%s/viscolor.txt", directory);

    FILE *file = fopen(path, "w");
    if (!file)
    {
      printf("FAIL: cannot make the viscolor.txt of the test\n");
      g_failures++;
    }
    else
    {
      fprintf(file, "; a line that says nothing\n");
      fprintf(file, "10,20,30\n");
      fprintf(file, "40,50,60\n");
      fclose(file);

      SkinColor colors[SKIN_VIS_COLORS];
      memset(colors, 0, sizeof(colors));

      wchar_t wide[1024];
      size_t at = 0;
      for (; directory[at] && at < sizeof(wide) - 1; at++)
        wide[at] = (wchar_t)(unsigned char)directory[at];
      wide[at] = 0;

      LoadVisColors(wide, NULL, colors);

      Check(colors[0] == 0xFF1E140A,
            "the colours of the analyser come out of the viscolor.txt of the skin");
      Check(colors[1] == 0xFF3C3228,
            "the colours of the analyser come out of the viscolor.txt of the skin");
      Check(colors[17] == 0xFF088418,
            "the colours that the skin does not have are the ones of the client");
    }
  }

  printf("%s\n", g_failures ? "FAIL" : "OK");
  return g_failures ? 1 : 0;
}
