/*
  The classic skin of winamp on macOS.

  The drawing follows the original code of the desktop client: the same
  bitmaps of the skin, the same places and the same sizes.  What is
  different is the way the pixels reach the display.
*/

#include "skin.h"

#include "skin_files.h"

/*
  The bits of the buttons and of the keys that are held down, the same
  way the client of windows has them.
*/
#include <bfc/platform/platform.h>

#include "../text.h"

#include <chrono>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* the places of the mouse on the window */
#define inreg(x, y, x2, y2) \
  (mouseX <= (x2) && mouseX >= (x) && mouseY <= (y2) && mouseY >= (y))

/* the time of the moment, in milliseconds */
static unsigned long NowMilliseconds()
{
  return (unsigned long)std::chrono::duration_cast<std::chrono::milliseconds>(
           std::chrono::steady_clock::now().time_since_epoch()).count();
}

/* ------------------------------------------------------------------ */
/* The skin                                                            */
/* ------------------------------------------------------------------ */

SkinRenderer::SkinRenderer()
  : buffer(0),
    source(0),
    backBuffer(0),
    mainBitmap(0),
    titleBarBitmap(0),
    fontBitmap(0),
    numbersBitmap(0),
    buttonsBitmap(0),
    playPauseBitmap(0),
    shuffleRepeatBitmap(0),
    monoStereoBitmap(0),
    volumeBitmap(0),
    balanceBitmap(0),
    positionBitmap(0),
    mouseX(0),
    mouseY(0),
    mouseType(0),
    mouseFlags(0),
    draggingVolume(false),
    draggingBalance(false),
    draggingPosition(false),
    dragOffset(0),
    songScrollPosition(0),
    songScrollWidth(0),
    songScrollLength(0),
    shadeScrollPosition(0),
    shadeScrollLength(0),
    draggingSongName(false),
    songNameDragX(0),
    songScrollPause(0),
    songScrollTime(0),
    pressedButton(-1),
    pressedShuffle(false),
    pressedRepeat(false),
    pressedEq(false),
    pressedPl(false),
    pressedEject(false),
    loaded(false)
{
  memset(&state, 0, sizeof(state));
  memset(&region, 0, sizeof(region));
  memset(analyserHeight, 0, sizeof(analyserHeight));
  memset(analyserPeak, 0, sizeof(analyserPeak));
  memset(analyserPeakSpeed, 0, sizeof(analyserPeakSpeed));

  state.volume = 255;
  state.bitrate = -1;
  state.mixrate = -1;
  state.songLength = -1;

  /* the list of the songs is written with a font of twelve points, the
     same way the client of windows writes it */
  state.playlistFontSize = 12;
  state.playlistScrollSize = 1;
  state.playlistWheelDouble = 1;

  /* the bands of the spectrum, the same way the client of windows has them */
  state.analyserMode = 1;
  state.analyserStyle = 0;
  state.analyserFalloff = 2;
  state.analyserPeaks = 1;
  state.analyserPeakFalloff = 1;
  state.analyserWideBands = 0;
  state.oscilloscopeStyle = 1;

  /* the name of the song scrolls by itself, the same way the client of
     windows does it */
  state.autoScroll = 1;

  /* the window of the player follows the mouse, the same way the client
     of windows does it */
  state.easyMove = 1;

  /* the windows of the player are put against each other when they are
     moved, the same way the client of windows puts them there */
  state.snap = 1;
  state.snapLength = 10;

  /* no button of the clutter bar is held down */
  state.pressedClutter = -1;

  /* the window of the player is in front of the other windows */
  state.active = 1;
  state.dimTitleBar = true;
  state.showClutterBar = true;

  buffer = SkinCreateCompatibleDC(0);
  source = SkinCreateCompatibleDC(0);
}

SkinRenderer::~SkinRenderer()
{
  unload();
  if (buffer)
    SkinDeleteDC(buffer);
  if (source)
    SkinDeleteDC(source);
}

void SkinRenderer::unload()
{
  /* the bitmap of the window goes with the context that holds it */
  if (buffer)
  {
    SkinSelectObject(buffer, 0);
    SkinDeleteObject(backBuffer);
    backBuffer = 0;
  }

  SkinDeleteObject(mainBitmap);
  SkinDeleteObject(titleBarBitmap);
  SkinDeleteObject(fontBitmap);
  SkinDeleteObject(numbersBitmap);
  SkinDeleteObject(buttonsBitmap);
  SkinDeleteObject(playPauseBitmap);
  SkinDeleteObject(shuffleRepeatBitmap);
  SkinDeleteObject(monoStereoBitmap);
  SkinDeleteObject(volumeBitmap);
  SkinDeleteObject(balanceBitmap);
  SkinDeleteObject(positionBitmap);

  mainBitmap = titleBarBitmap = fontBitmap = numbersBitmap = 0;
  buttonsBitmap = playPauseBitmap = shuffleRepeatBitmap = 0;
  monoStereoBitmap = volumeBitmap = balanceBitmap = positionBitmap = 0;

  free(region.points);
  memset(&region, 0, sizeof(region));

  loaded = false;
}

bool SkinRenderer::loadBitmaps(const wchar_t *directory, const wchar_t *builtinDirectory)
{
  mainBitmap = LoadSkinBitmap(directory, builtinDirectory, "main.bmp");
  if (!mainBitmap)
    mainBitmap = LoadSkinBitmap(directory, builtinDirectory, "MAIN.BMP");
  if (!mainBitmap)
    return false;

  titleBarBitmap = LoadSkinBitmap(directory, builtinDirectory, "titlebar.bmp");
  fontBitmap = LoadSkinBitmap(directory, builtinDirectory, "text.bmp");
  numbersBitmap = LoadSkinBitmap(directory, builtinDirectory, "numbers.bmp");
  buttonsBitmap = LoadSkinBitmap(directory, builtinDirectory, "cbuttons.bmp");
  if (!buttonsBitmap)
    buttonsBitmap = LoadSkinBitmap(directory, builtinDirectory, "CBUTTONS.BMP");
  playPauseBitmap = LoadSkinBitmap(directory, builtinDirectory, "playpaus.bmp");
  if (!playPauseBitmap)
    playPauseBitmap = LoadSkinBitmap(directory, builtinDirectory, "PLAYPAUS.BMP");
  shuffleRepeatBitmap = LoadSkinBitmap(directory, builtinDirectory, "shufrep.bmp");
  if (!shuffleRepeatBitmap)
    shuffleRepeatBitmap = LoadSkinBitmap(directory, builtinDirectory, "SHUFREP.BMP");
  monoStereoBitmap = LoadSkinBitmap(directory, builtinDirectory, "monoster.bmp");
  if (!monoStereoBitmap)
    monoStereoBitmap = LoadSkinBitmap(directory, builtinDirectory, "MONOSTER.BMP");
  volumeBitmap = LoadSkinBitmap(directory, builtinDirectory, "volume.bmp");
  balanceBitmap = LoadSkinBitmap(directory, builtinDirectory, "balance.bmp");
  if (!balanceBitmap)
    balanceBitmap = LoadSkinBitmap(directory, builtinDirectory, "BALANCE.BMP");
  positionBitmap = LoadSkinBitmap(directory, builtinDirectory, "posbar.bmp");
  if (!positionBitmap)
    positionBitmap = LoadSkinBitmap(directory, builtinDirectory, "POSBAR.BMP");

  return true;
}

/*
  Reads the shape of the window out of the region.txt of the skin.  The
  file holds the points of the outline of the window in the section
  "Normal", and the number of the points in "NumPoints".
*/
bool SkinRenderer::loadRegion(const wchar_t *directory)
{
  if (!directory || !directory[0])
    return false;

  char path[1024];
  SkinPath(path, sizeof(path), directory, "region.txt");
  if (!path[0])
    return false;

  FILE *file = fopen(path, "r");
  if (!file)
    return false;

  char section[64] = {0};
  char line[4096];
  int numPoints = 0;
  int *points = 0;
  int count = 0;
  int capacity = 0;

  while (fgets(line, sizeof(line), file))
  {
    char *start = line;
    while (*start == ' ' || *start == '\t')
      start++;

    if (*start == '[')
    {
      char *end = strchr(start, ']');
      if (end)
      {
        size_t length = (size_t)(end - start - 1);
        if (length >= sizeof(section))
          length = sizeof(section) - 1;
        memcpy(section, start + 1, length);
        section[length] = 0;
      }
      continue;
    }

    char *equals = strchr(start, '=');
    if (!equals)
      continue;

    *equals = 0;
    char *name = start;
    char *value = equals + 1;

    /* the name of the key */
    char *nameEnd = name + strlen(name);
    while (nameEnd > name && (nameEnd[-1] == ' ' || nameEnd[-1] == '\t'))
    {
      nameEnd--;
      *nameEnd = 0;
    }

    if (strcmp(section, "Normal") != 0)
      continue;

    if (strcmp(name, "NumPoints") == 0)
    {
      numPoints = (int)strtol(value, nullptr, 10);
      continue;
    }

    if (strcmp(name, "PointList") != 0)
      continue;

    /* the points come in pairs: the x and the y of every point */
    char *p = value;
    while (*p)
    {
      while (*p == ' ' || *p == '\t' || *p == ',' || *p == '\r' || *p == '\n')
        p++;
      if (!*p)
        break;

      int value2 = 0;
      int sign = 1;
      if (*p == '-')
      {
        sign = -1;
        p++;
      }
      int digits = 0;
      while (*p >= '0' && *p <= '9')
      {
        value2 = value2 * 10 + (*p++ - '0');
        digits++;
      }
      if (!digits)
        break;

      if (count + 2 > capacity)
      {
        capacity = capacity ? capacity * 2 : 64;
        int *bigger = (int *)realloc(points, sizeof(int) * capacity);
        if (!bigger)
        {
          free(points);
          fclose(file);
          return false;
        }
        points = bigger;
      }
      points[count++] = value2 * sign;
    }
  }

  fclose(file);

  /* the points come in pairs, so the number of them is half of the count */
  int total = count / 2;
  if (numPoints > 0 && numPoints < total)
    total = numPoints;

  if (total < 3)
  {
    free(points);
    return false;
  }

  free(region.points);
  region.points = points;
  region.numPoints = total;
  return true;
}

bool SkinRenderer::load(const wchar_t *directory, const wchar_t *builtinDirectory)
{
  unload();

  if (!loadBitmaps(directory, builtinDirectory))
    return false;

  /* the window of the player is 275 by 116 pixels */
  if (buffer)
    SkinDeleteDC(buffer);
  buffer = SkinCreateCompatibleDC(0);

  backBuffer = SkinCreateCompatibleBitmap(buffer, SKIN_WINDOW_WIDTH, SKIN_WINDOW_HEIGHT);
  if (!backBuffer)
    return false;

  SkinSelectObject(buffer, backBuffer);

  /* the window of the player is drawn out of the bitmap of the skin */
  SkinSelectObject(source, mainBitmap);
  SkinBitBlt(buffer, 0, 0, SKIN_WINDOW_WIDTH, SKIN_WINDOW_HEIGHT, source, 0, 0, SRCCOPY);

  loadRegion(directory);

  readFont();

  /* the colours of the visualiser of the skin */
  LoadVisColors(directory, builtinDirectory, visColors);

  loaded = true;

  /* the window is drawn once, so that it has its parts */
  refresh();

  return true;
}

/*
  Draws the whole window.  The order is the one of the client: the
  background of the skin, then the parts of the window on top of it.
*/
void SkinRenderer::refresh()
{
  if (!loaded || !buffer)
    return;

  /*
    A window that is rolled up shows only its bar of the title, with the
    name of the song and the time of it on it.
  */
  if (state.windowShade)
  {
    drawShadeBar();
    return;
  }

  drawTitleBar();
  drawTitleButtons();
  drawClutterBar();
  drawSongName();
  drawTime();

  /* a plugin of the visualiser draws the sound in a window of its own */
  if (!state.visPlugin)
    drawSpectrum(buffer, 24, 43, 76, 16, true);

  drawPlayIcon();
  drawButtonBar();
  drawPositionBar();
  drawVolumeBar();
  drawBalanceBar();
  drawShuffle();
  drawRepeat();
  drawEqPlButtons();
  drawMonoStereo();
  drawBitMixRate();
  drawEject();
}

/* ------------------------------------------------------------------ */
/* The drawing                                                         */
/* ------------------------------------------------------------------ */

/*
  The font of the skin is a bitmap with the characters in it.  This is
  the place of every character in it, the same as in the client.
*/
void SkinRenderer::getXYFromChar(wchar_t c, int *x, int *y)
{
  int column, row = 0;

  /*
    The letters that are not in the font of the skin are put near the
    letter of the language of them that is in it, the same way the client
    of windows does it.
  */
  switch (c)
  {
    case 0x00B0: c = L'0'; break;   /* the degree */
    case 0x00C6: c = L'A'; break;   /* AE */
    case 0x00C7: c = L'C'; break;   /* C with a cedilla */
    case 0x00C9: c = L'E'; break;   /* E with an acute accent */
    case 0x00D1: c = L'N'; break;   /* N with a tilde */
    case 0x00DC: c = L'U'; break;   /* U with a diaeresis */
    case 0x00E1: case 0x00E2: case 0x00E6: c = L'a'; break;   /* a with an acute accent, a with a circumflex, ae */
    case 0x00E7: c = L'c'; break;   /* c with a cedilla */
    case 0x00E8: case 0x00E9: case 0x00EA: case 0x00EB: c = L'e'; break;   /* e with a grave accent, e with an acute accent, e with a circumflex, e with a diaeresis */
    case 0x00EC: case 0x00ED: case 0x00EE: case 0x00EF: c = L'i'; break;   /* i with a grave accent, i with an acute accent, i with a circumflex, i with a diaeresis */
    case 0x00F1: c = L'n'; break;   /* n with a tilde */
    case 0x00F2: case 0x00F3: case 0x00F4: c = L'o'; break;   /* o with a grave accent, o with an acute accent, o with a circumflex */
    case 0x00F9: case 0x00FA: case 0x00FB: case 0x00FC: c = L'u'; break;   /* u with a grave accent, u with an acute accent, u with a circumflex, u with a diaeresis */
    case 0x00FF: c = L'y'; break;   /* y with a diaeresis */
    case 0x0083: c = L'f'; break;   /* f with a hook */
    default: break;
  }

  if (c <= L'Z' && c >= L'A')
    column = c - 'A';
  else if (c <= L'z' && c >= L'a')
    column = c - 'a';
  else
  {
    row = 6;
    if (c == L'\1')
      column = 10;
    else if (c == L'.')
      column = 11;
    else if (c <= L'9' && c >= L'0')
      column = c - '0';
    else if (c == L':')
      column = 12;
    else if (c == L'(')
      column = 13;
    else if (c == L')')
      column = 14;
    else if (c == L'-')
      column = 15;
    else if (c == L'\'' || c == L'`')
      column = 16;
    else if (c == L'!')
      column = 17;
    else if (c == L'_')
      column = 18;
    else if (c == L'+')
      column = 19;
    else if (c == L'\\')
      column = 20;
    else if (c == L'/')
      column = 21;
    else if (c == L'[' || c == L'{' || c == L'<')
      column = 22;
    else if (c == L']' || c == L'}' || c == L'>')
      column = 23;
    else if (c == L'~' || c == L'^')
      column = 24;
    else if (c == L'&')
      column = 25;
    else if (c == L'%')
      column = 26;
    else if (c == L',')
      column = 27;
    else if (c == L'=')
      column = 28;
    else if (c == L'$')
      column = 29;
    else if (c == L'#')
      column = 30;
    else
    {
      row = 12;
      if (c == L'?')
        column = 3;
      else if (c == L'*')
        column = 4;
      else
      {
        row = 0;
        if (c == L'"')
          column = 26;
        else if (c == L'@')
          column = 27;
        else
          column = 30;
      }
    }
  }

  *x = column * 5;
  *y = row;
}

/*
  The spectrum analyser of the window.

  The bars are drawn over the grid of the visualiser of the skin, the
  same way the client of windows does it: every band of the sound is a
  bar that grows from the bottom of the place of the visualiser, and the
  colour of it goes from the green at the bottom to the red at the top.

  The bar falls a little when the sound is less, and the mark of the top
  of it falls too, the same way the client of windows does it.
*/
void SkinRenderer::drawSpectrum(SkinDCHandle dc, int left, int top, int width, int height, bool withBackground)
{
  if (!mainBitmap)
    return;

  /*
    The grid of the visualiser is part of the bitmap of the skin, so it
    is put back before the bars are drawn over it.
  */
  if (withBackground)
  {
    SkinBitmapHandle old = SkinSelectObject(source, mainBitmap);
    SkinBitBlt(dc, left, top, width, height, source, left, top, SRCCOPY);
    SkinSelectObject(source, old);
  }

  /* the visualiser shows nothing when it is turned off */
  if (state.analyserMode == 0)
    return;

  /*
    The shape of the sound is drawn as the oscilloscope of the client of
    windows: the points of it are the points of the sound, the lines
    between them or the whole of the sound, the same way the client of
    windows draws it with the option of it.
  */
  if (state.analyserMode == 2)
  {
    int last = 8;

    for (int x = 0; x < SPECTRUM_BANDS; x++)
    {
      /* the place of the point of the sound in the rows of the visualiser */
      int value = state.waveform[x] + 8;
      if (value < 0) value = 0;
      if (value > 15) value = 15;

      /* the place of the point of the sound in the width of the place */
      int at = left + (x * width) / SPECTRUM_BANDS;

      /* the colour of the line, the same way the client of windows has it */
      int color = value / 2 - 4;
      if (color < 0) color = -color;
      color += 18;

      if (state.oscilloscopeStyle == 0)
      {
        /* the points of the sound are the points of the picture */
        SkinSetPixel(dc, at, top + height - 1 - value, visColors[color]);
        continue;
      }

      if (state.oscilloscopeStyle == 2)
      {
        /* the whole of the sound is drawn from the middle of it */
        if (value > 7)
        {
          for (int row = value; row > 7; row--)
            SkinSetPixel(dc, at, top + height - 1 - row, visColors[color]);
        }
        else
        {
          for (int row = value; row <= 7; row++)
            SkinSetPixel(dc, at, top + height - 1 - row, visColors[color]);
        }

        continue;
      }

      int from = last;
      last = value;

      /* the line from the point before to this one */
      if (value > from)
      {
        for (int row = from; row <= value; row++)
          SkinSetPixel(dc, at, top + height - 1 - row, visColors[color]);
      }
      else
      {
        for (int row = value; row <= from; row++)
          SkinSetPixel(dc, at, top + height - 1 - row, visColors[color]);
      }
    }

    return;
  }

  /*
    The bars of the analyser of the client of windows are three pixels
    wide with a gap between them, and every bar is the sound of the four
    bands of the sound that are in it.  When the bands are wide, every
    band of the sound is a bar of its own, the same way the client of
    windows draws it with the option of it.
  */
  static const int falloffs[5] = {3, 6, 12, 16, 32};
  static const float peakFalloffs[5] = {1.05f, 1.1f, 1.2f, 1.4f, 1.6f};

  int falloff = state.analyserFalloff;
  if (falloff < 0) falloff = 0;
  if (falloff > 4) falloff = 4;

  int peakFalloff = state.analyserPeakFalloff;
  if (peakFalloff < 0) peakFalloff = 0;
  if (peakFalloff > 4) peakFalloff = 4;

  bool wide = state.analyserWideBands != 0;

  int bars = wide ? SPECTRUM_BANDS : (SPECTRUM_BANDS + 3) / 4;

  /* the bars that do not fit in the place are left out */
  if (bars * (wide ? 1 : 4) > width)
    bars = width / (wide ? 1 : 4);

  for (int bar = 0; bar < bars; bar++)
  {
    /* the sound of the bands of the bar */
    int value = 0;

    if (wide)
    {
      value = state.spectrum[bar];
    }
    else
    {
      for (int i = 0; i < 4; i++)
      {
        int band = bar * 4 + i;
        if (band < SPECTRUM_BANDS)
          value += state.spectrum[band];
      }
      value /= 4;
    }

    /*
      The height of the bar is the sound of it, and the place of the
      visualiser is sixteen rows high, the same way the client of
      windows has it.
    */
    int rows = value;
    if (rows > 15) rows = 15;

    /*
      The bar falls a little when the sound is less, the same way the
      client of windows lets it fall.
    */
    if ((rows << 4) < analyserHeight[bar])
    {
      analyserHeight[bar] -= falloffs[falloff];
      rows = analyserHeight[bar] >> 4;
    }
    else
    {
      analyserHeight[bar] = rows << 4;
    }

    if (analyserHeight[bar] < 0) analyserHeight[bar] = 0;
    if (rows < 0) rows = 0;

    /* the mark of the top of the bar */
    if (analyserPeak[bar] <= rows * 256)
    {
      analyserPeak[bar] = rows * 256;
      analyserPeakSpeed[bar] = 3.0f;
    }

    /*
      The colour of the bar: the green at the bottom and the red at the
      top in the normal way of it, the fire of the client of windows or
      the line of it, the same way the client of windows colours it with
      the option of it.
    */
    int color = 17;
    if (state.analyserStyle == 1)
      color = rows + 2;
    else if (state.analyserStyle == 2)
      color = 17 - rows;

    /* the bar itself, three pixels wide */
    for (int column = 0; column < (wide ? 1 : 3); column++)
    {
      int at = left + bar * (wide ? 1 : 4) + column;

      for (int row = 0; row < rows; row++)
      {
        int shade = color;
        if (state.analyserStyle != 2)
          shade = color - row;

        if (shade < 2) shade = 2;
        if (shade >= SKIN_VIS_COLORS) shade = SKIN_VIS_COLORS - 1;

        SkinSetPixel(dc, at, top + height - 1 - row, visColors[shade]);
      }

      /* the mark of the top of the bar */
      if (state.analyserPeaks)
      {
        int peak = analyserPeak[bar] / 256;
        if (analyserPeak[bar] > 0 && peak <= 15)
          SkinSetPixel(dc, at, top + height - 1 - peak, visColors[23]);
      }
    }

    /* the mark falls, and it falls faster and faster */
    analyserPeak[bar] -= (int)analyserPeakSpeed[bar];
    analyserPeakSpeed[bar] *= peakFalloffs[peakFalloff];

    if (analyserPeak[bar] < 0) analyserPeak[bar] = 0;
  }
}

/*
  The title bar of the window.  It comes out of the bitmap of the title
  bar of the skin.
*/
void SkinRenderer::drawTitleBar()
{
  if (!titleBarBitmap)
    return;

  SkinBitmapHandle old = SkinSelectObject(source, titleBarBitmap);

  /*
    The bar of the title of the window of the player.  The skin has one
    for the window that is in front and one for the window that is not,
    the same way the client of windows has them.
  */
  /*
    The bar of the title is dimmed when the window is not in front, the
    same way the client of windows dims it.  The dimming is only done
    when the option of it is on.
  */
  bool inFront = state.active || !state.dimTitleBar;

  int row = inFront ? 0 : 15;

  /* the secret word of the client of windows has one of its own */
  if (state.egg)
    row = inFront ? 57 : 72;

  SkinBitBlt(buffer, 0, 0, SKIN_WINDOW_WIDTH, 14, source, 27, row, SRCCOPY);
  SkinSelectObject(source, old);
}

/*
  The bar of the window that is rolled up.  It is the bar of the title
  of the skin, the one that is made for a window that is rolled up, with
  the name of the song, the time of it and the place of it in the song
  on it, the same way the client of windows does it.
*/
void SkinRenderer::drawShadeBar()
{
  if (!titleBarBitmap)
    return;

  SkinBitmapHandle old = SkinSelectObject(source, titleBarBitmap);

  /*
    The bar of the title of a window that is rolled up.  The skin has one
    for the window that is in front and one for the window that is not,
    the same way the client of windows has them.
  */
  bool inFront = state.active || !state.dimTitleBar;

  SkinBitBlt(buffer, 0, 0, SKIN_WINDOW_WIDTH, 14, source, 27, inFront ? 29 : 42, SRCCOPY);

  /* the place of the song in the song */
  int position = (state.position * 12) / 256;
  position++;
  if (position < 1) position = 1;
  if (position > 13) position = 13;

  int part;
  if (position < 6) part = 0;
  else if (position < 9) part = 1;
  else part = 2;
  SkinBitBlt(buffer, 226, 4, 17, 7, source, 0, 36, SRCCOPY);
  SkinBitBlt(buffer, 226 + position, 4, 3, 7, source, 17 + part * 3, 36, SRCCOPY);

  SkinSelectObject(source, old);

  /* the buttons of the title bar are drawn on top of it */
  drawTitleButtons();

  /* the name of the song scrolls in the first little display of the bar */
  drawShadeSongName();

  /* the time of the song is written on the second display of the bar */
  drawShadeTime();
}

/*
  The name of the song in the bar of a window that is rolled up.  It is
  written in the little display of the bar and it scrolls there, the same
  way the name of the song scrolls in the window of the client of
  windows.
*/
void SkinRenderer::drawShadeSongName()
{
  if (!fontBitmap)
    return;

  /*
    The place of the name in the bar of the client of windows.  It is the
    little display that is at the left of the time, the same way the
    client of windows has it.
  */
  const int left = 78;
  const int right = 118;
  const int top = 4;

  const wchar_t *text = state.errorText[0] ? state.errorText : state.songTitle;
  if (!text[0])
    text = L"Winamp";

  /* the display is cleared with the background of its own place */
  SkinColor background = SkinGetPixel(source, left + 1, top);
  for (int x = left; x < right; x++)
  {
    for (int y = top; y < top + 6; y++)
      SkinSetPixel(buffer, x, y, background);
  }

  int length = (int)wcslen(text);

  if (length * 5 <= right - left)
  {
    shadeScrollLength = 0;
    shadeScrollPosition = 0;

    drawFontText(text, left, right, top, 0);
    return;
  }

  /* the name is written twice with a sign between, so that it scrolls */
  std::wstring doubled = std::wstring(text) + L"  ***  " + text;

  /* the width of the text and of the sign between the two copies */
  shadeScrollLength = (length + 7) * 5;

  /* the place of the text goes back to the beginning */
  while (shadeScrollPosition < 0)
    shadeScrollPosition += shadeScrollLength;
  while (shadeScrollPosition >= shadeScrollLength)
    shadeScrollPosition -= shadeScrollLength;

  drawFontText(doubled.c_str(), left, right, top, shadeScrollPosition);
}

/*
  The time of the song in the bar of a window that is rolled up.  It is
  written with the font of the skin, the same way the client of windows
  writes it.
*/
void SkinRenderer::drawShadeTime()
{
  if (!fontBitmap)
    return;

  /* the place of the time in the bar of the client of windows */
  const int left = 130;
  const int right = 157;
  const int top = 4;

  /* the display is cleared with the background of its own place */
  SkinColor background = SkinGetPixel(source, left + 1, top);
  for (int x = left; x < right; x++)
  {
    for (int y = top; y < top + 6; y++)
      SkinSetPixel(buffer, x, y, background);
  }

  int minutes = state.minutes;
  int seconds = state.seconds;
  if (minutes < 0) minutes = 0;
  if (seconds < 0) seconds = 0;

  wchar_t time[32];
  swprintf(time, sizeof(time) / sizeof(time[0]), L"%d:%02d", minutes, seconds);

  /* the time is in the middle of the display */
  int width = (int)wcslen(time) * 5;
  int at = left + ((right - left) - width) / 2;
  if (at < left) at = left;

  drawFontText(time, at, right, top, 0);
}

/*
  Writes the text with the font of the skin.  The place of the text
  moves by the position, the same way the client of windows writes the
  name of the song.
*/
void SkinRenderer::drawFontTextTo(SkinDCHandle dc, const wchar_t *text, int left, int right, int top)
{
  if (!fontBitmap || !dc || !text || !text[0])
    return;

  SkinBitmapHandle old = SkinSelectObject(source, fontBitmap);

  int xp = left;
  while (xp < right && *text)
  {
    int column, row;
    getXYFromChar(*text++, &column, &row);

    if (xp >= right - 5)
    {
      SkinBitBlt(dc, xp, top, right - xp, 6, source, column, row, SRCCOPY);
      xp = right;
    }
    else
    {
      SkinBitBlt(dc, xp, top, 5, 6, source, column, row, SRCCOPY);
      xp += 5;
    }
  }

  SkinSelectObject(source, old);
}

void SkinRenderer::drawFontText(const wchar_t *text, int left, int right, int top, int position)
{
  SkinBitmapHandle old = SkinSelectObject(source, fontBitmap);

  const wchar_t *str = text + position / 5;
  int offset = position % 5;
  int xp = left - offset;

  while (xp < right && *str)
  {
    int column, row;
    getXYFromChar(*str++, &column, &row);

    if (xp >= right - 5)
    {
      SkinBitBlt(buffer, xp, top, right - xp, 6, source, column, row, SRCCOPY);
      xp = right;
    }
    else
    {
      SkinBitBlt(buffer, xp, top, 5 - offset, 6, source, column + offset, row, SRCCOPY);
      xp += 5 - offset;
      offset = 0;
    }
  }

  while (xp < right)
  {
    SkinBitBlt(buffer, xp++, top, 1, 6, source, 4, 0, SRCCOPY);
  }

  SkinSelectObject(source, old);
}

/*
  The buttons of the title bar: the menu, the shade, the minimize and
  the close.
*/
void SkinRenderer::drawTitleButtons()
{
  if (!titleBarBitmap)
    return;

  SkinBitmapHandle old = SkinSelectObject(source, titleBarBitmap);

  /* the menu */
  SkinBitBlt(buffer, 6, 3, 9, 9, source, 0, 0, SRCCOPY);
  /* the minimize */
  SkinBitBlt(buffer, 244, 3, 9, 9, source, 9, 0, SRCCOPY);
  /* the close */
  SkinBitBlt(buffer, 264, 3, 9, 9, source, 18, 0, SRCCOPY);
  /* the shade, or the button that rolls the window up again */
  SkinBitBlt(buffer, 254, 3, 9, 9, source, 0, state.windowShade ? 27 : 18, SRCCOPY);

  SkinSelectObject(source, old);
}

/*
  The clutter bar: the little row of buttons at the left of the window
  that has the options of the player in it.  It comes out of the bitmap
  of the title bar of the skin, the same way the client of windows draws
  it.
*/
void SkinRenderer::drawClutterBar()
{
  if (!titleBarBitmap)
    return;

  SkinBitmapHandle old = SkinSelectObject(source, titleBarBitmap);

  /*
    The bar is drawn in another way when a button of it is held down:
    the button that is held down is lit, the same way the client of
    windows lights it.
  */
  int pressed = state.pressedClutter;

  /*
    The bar is shown when the option of it is on, or when the mouse is
    on it, the same way the client of windows shows it.
  */
  bool onIt = mouseX >= 10 && mouseX < 18 && mouseY >= 22 && mouseY < 65;
  bool show = state.showClutterBar || onIt || pressed >= 0;

  int at = 304;
  int row = 0;

  if (pressed >= 0)
  {
    /* the button that is held down is lit */
    at = 304 + pressed * 8;
    row = 44;
  }
  else if (!show)
  {
    /* the bar is empty, for the buttons of it are not shown */
    at = 312;
  }

  /* the bar itself */
  SkinBitBlt(buffer, 10, 22, 8, 43, source, at, row, SRCCOPY);

  /*
    The light of the window that is always in front of the other windows
    is lit when it is, the same way the client of windows lights it.
  */
  if (pressed != 1 && show)
  {
    if (state.alwaysOnTop)
      SkinBitBlt(buffer, 11, 33, 7, 8, source, 313, 44, SRCCOPY);
    else
      SkinBitBlt(buffer, 11, 33, 7, 8, source, 305, 11, SRCCOPY);
  }

  /* the light of the window that is twice the size is lit when it is */
  if (pressed != 3 && show)
  {
    if (state.doubleSize)
      SkinBitBlt(buffer, 11, 49, 7, 6, source, 329, 44, SRCCOPY);
    else
      SkinBitBlt(buffer, 11, 49, 7, 6, source, 305, 27, SRCCOPY);
  }

  SkinSelectObject(source, old);
}

/*
  The name of the song.  It is drawn with the font of the skin, and it
  scrolls when it does not fit.
*/
/*
  The font of the skin.

  The window of the classic player takes its letters out of the bitmap of
  the skin, where they are in a grid of five pixels.  A skin that has
  another font is drawn with a font of the system, the same way the client
  of windows does it when the skin has no font of its own.
*/
void SkinRenderer::readFont()
{
  fontBackground = 0;
  fontForeground = 0xFFFFFF;
  classicFont = false;

  if (!fontBitmap)
    return;

  SkinBitmapHandle old = SkinSelectObject(source, fontBitmap);
  if (!old)
    return;

  /* the background of the font is the colour of the empty place of it */
  fontBackground = SkinGetPixel(source, 150, 4);

  /*
    The colour of the letters is the one that differs the most from the
    background, the same way the client of windows finds it.
  */
  int distance = 0;
  for (int y = 0; y < 6; y++)
  {
    for (int x = 0; x < 20; x++)
    {
      SkinColor color = SkinGetPixel(source, x, y);

      int a = (int)(color & 0xFF) - (int)(fontBackground & 0xFF);
      int b = (int)((color >> 8) & 0xFF) - (int)((fontBackground >> 8) & 0xFF);
      int c = (int)((color >> 16) & 0xFF) - (int)((fontBackground >> 16) & 0xFF);

      int d = a * a + b * b + c * c;
      if (d > distance)
      {
        distance = d;
        fontForeground = color;
      }
    }
  }

  /*
    The letters of the alphabet are in a row of five pixels in the font of
    the classic window, so the place of the last one of them tells whether
    the font of the skin is that one.
  */
  for (int y = 0; y < 6 && !classicFont; y++)
  {
    for (int x = 125; x < 130; x++)
    {
      if (SkinGetPixel(source, x, y) != fontBackground)
      {
        classicFont = true;
        break;
      }
    }
  }

  SkinSelectObject(source, old);
}

/*
  The name of the song is written in the place of the title of the window.
  When the name is too long for the place, it is written twice with a
  sign between, and the place it is written in moves, the same way the
  client of windows does it.
*/
void SkinRenderer::drawSongName()
{
  if (!fontBitmap)
    return;

  /*
    The text of the song is the name of it and the length of it, the
    same way the client of windows writes it.  The name of the song is a
    wide string, and the wide functions of the printf of the system on
    macOS turn it into the letters of the locale, so the text is made
    out of the parts of it.
  */
  std::wstring text;
  if (state.errorText[0])
  {
    /*
      The error of a song that cannot be played takes the place of the
      name of the song, the same way the client of windows shows it.
    */
    text = state.errorText;
  }
  else if (state.songTitle[0])
  {
    /*
      The place of the song in the list of the songs is shown with the
      name of it, the same way the client of windows shows it when the
      option of it is on.
    */
    if (state.showSongNumber && state.songNumber > 0)
      text = WideNumber(state.songNumber) + L". ";

    text += state.songTitle;

    if (state.songLength >= 0)
      text += L" (" + WideTime(state.songLength / 60, state.songLength % 60) + L")";
  }
  else
    text = L"Winamp";

  /* the place of the name */
  const int left = 111;
  const int right = 265;
  const int width = right - left;

  if (!classicFont || !state.skinFont)
  {
    /*
      The font of the skin is not the font of the classic window, or the
      option that says that the name of the song is written with it is
      off, so the name of the song is drawn with a font of the system.
    */
    SkinFontHandle font = SkinCreateFont(-9, 0, 0, 0, 400, 0, 0, 0, 0, 0, 0, 0, 0, L"");
    if (!font)
      return;

    SkinFontHandle oldFont = SkinSelectObjectFont(buffer, font);
    SkinSetTextColor(buffer, fontForeground);

    /*
      The place of the name is cleared with the background of the font,
      the same way the client of windows clears it before it writes the
      name of the song in it.
    */
    for (int x = left; x < right; x++)
    {
      for (int y = 24; y < 37; y++)
        SkinSetPixel(buffer, x, y, fontBackground);
    }

    SkinTextMetric metric;
    if (SkinGetTextMetrics(buffer, &metric) != 0 && metric.tmAscent > 0)
    {
      SkinPoint size;
      SkinGetTextExtentPoint(buffer, text.c_str(), -1, &size);

      if (size.x > width)
      {
        /* the name is written twice, so that it can scroll */
        std::wstring doubled = text + L"  ***  " + text;

        SkinPoint whole;
        SkinGetTextExtentPoint(buffer, doubled.c_str(), -1, &whole);

        SkinPoint spacer;
        SkinGetTextExtentPoint(buffer, L"  ***  ", -1, &spacer);

        songScrollWidth = size.x;
        songScrollLength = size.x + spacer.x;

        /* the place of the text goes back to the beginning */
        while (songScrollPosition < 0)
          songScrollPosition += songScrollLength;
        while (songScrollPosition >= songScrollLength)
          songScrollPosition -= songScrollLength;

        /* the name is written in the place, and what is left of it is cut */
        SkinSetClipRect(buffer, left, 24, right, 33);

        SkinRect rect;
        rect.left = left - songScrollPosition;
        rect.top = 33 - metric.tmAscent;
        rect.right = right;
        rect.bottom = 33;

        SkinDrawText(buffer, doubled.c_str(), -1, &rect, TA_LEFT);

        SkinSetClipRect(buffer, 0, 0, SKIN_WINDOW_WIDTH, SKIN_WINDOW_HEIGHT);
      }
      else
      {
        songScrollWidth = 0;
        songScrollLength = 0;
        songScrollPosition = 0;

        /* the letters sit on the line of the bottom of the place */
        SkinRect rect;
        rect.left = left;
        rect.top = 33 - metric.tmAscent;
        rect.right = right;
        rect.bottom = 33;

        SkinDrawText(buffer, text.c_str(), -1, &rect, TA_LEFT);
      }
    }

    SkinSelectObjectFont(buffer, oldFont);
    SkinDeleteObjectFont(font);
    return;
  }

  SkinBitmapHandle old = SkinSelectObject(source, fontBitmap);

  /* the place of the name is cleared with the background of the font */
  for (int x = left; x < right; x++)
  {
    for (int y = 27; y < 33; y++)
      SkinSetPixel(buffer, x, y, fontBackground);
  }

  int length = (int)wcslen(text.c_str());

  if (length * 5 > width)
  {
    /* the name is written twice with a sign between, so that it scrolls */
    std::wstring doubled = text + L"  ***  " + text;

    /* the width of the text and of the sign between the two copies */
    songScrollWidth = length * 5;
    songScrollLength = (length + 7) * 5;

    /* the place of the text goes back to the beginning */
    while (songScrollPosition < 0)
      songScrollPosition += songScrollLength;
    while (songScrollPosition >= songScrollLength)
      songScrollPosition -= songScrollLength;

    int position = songScrollPosition;

    /* the characters are written from the one the place is at */
    const wchar_t *str = doubled.c_str() + position / 5;
    int offset = position % 5;
    int xp = left - offset;

    while (xp < right && *str)
    {
      int column, row;
      getXYFromChar(*str++, &column, &row);

      if (xp >= right - 5)
      {
        SkinBitBlt(buffer, xp, 27, right - xp, 6, source, column, row, SRCCOPY);
        xp = right;
      }
      else
      {
        SkinBitBlt(buffer, xp, 27, 5 - offset, 6, source, column + offset, row, SRCCOPY);
        xp += 5 - offset;
        offset = 0;
      }
    }

    while (xp < right)
    {
      SkinBitBlt(buffer, xp++, 27, 1, 6, source, 4, 0, SRCCOPY);
    }
  }
  else
  {
    songScrollWidth = 0;
    songScrollLength = 0;
    songScrollPosition = 0;

    for (int i = 0; i < length; i++)
    {
      if (left + i * 5 >= right)
        break;

      int column, row;
      getXYFromChar(text.c_str()[i], &column, &row);
      SkinBitBlt(buffer, left + i * 5, 27, 5, 6, source, column, row, SRCCOPY);
    }
  }

  SkinSelectObject(source, old);
}

/*
  The name of the song scrolls a little, the same way the client of
  windows does it: the text moves five pixels every two hundred
  milliseconds, and it waits while the mouse has hold of it or while
  another bar of the window is being dragged.
*/
void SkinRenderer::advanceSongScroll()
{
  /* the scroll happens every 200 ms, the same way the client of windows does it */
  unsigned long now = NowMilliseconds();
  if (now - songScrollTime < 200)
    return;
  songScrollTime = now;

  /*
    A window that is rolled up into a bar shows the name of the song in
    its little display, and that scrolls there.
  */
  if (state.windowShade)
  {
    if (shadeScrollLength > 0)
      shadeScrollPosition += 5;
    return;
  }

  /* the mouse has hold of the name of the song */
  if (draggingSongName)
    return;

  /*
    The name of the song does not scroll by itself when the switch of it
    is off, the same way the client of windows does it.
  */
  if (!state.autoScroll)
    return;

  /* the scroll waits a while after the mouse let the name of the song go */
  if (songScrollPause > 0)
  {
    songScrollPause--;
    return;
  }

  /* the scroll waits while another bar of the window is being dragged */
  if (draggingVolume || draggingBalance || draggingPosition)
    return;

  if (songScrollLength <= 0)
    return;

  songScrollPosition += 5;
}

/*
  The time of the song.  The digits come out of the bitmap of the
  numbers of the skin.
*/
void SkinRenderer::drawTime()
{
  if (!numbersBitmap)
    return;

  SkinBitmapHandle old = SkinSelectObject(source, numbersBitmap);

  int minutes = state.minutes;
  int seconds = state.seconds;
  if (minutes < 0) minutes = 0;
  if (seconds < 0) seconds = 0;

  /* the sign of the time that is left */
  if (state.timeLeftMode)
  {
    /*
      The sign is a little line out of the numbers of the skin, the same
      way the client of windows draws it.
    */
    SkinBitBlt(buffer, 36 + 4 - 2, 32, 5, 1, source, 20, 6, SRCCOPY);
  }
  else
  {
    SkinBitBlt(buffer, 36 + 4, 32, 5, 1, source, 9, 6, SRCCOPY);
  }

  /* the minutes */
  if (minutes / 100)
    SkinBitBlt(buffer, 36, 26, 9, 13, source, ((minutes / 100) % 10) * 9, 0, SRCCOPY);
  SkinBitBlt(buffer, 48, 26, 9, 13, source, ((minutes / 10) % 10) * 9, 0, SRCCOPY);
  SkinBitBlt(buffer, 60, 26, 9, 13, source, (minutes % 10) * 9, 0, SRCCOPY);

  /* the seconds */
  SkinBitBlt(buffer, 78, 26, 9, 13, source, ((seconds / 10) % 10) * 9, 0, SRCCOPY);
  SkinBitBlt(buffer, 90, 26, 9, 13, source, (seconds % 10) * 9, 0, SRCCOPY);

  SkinSelectObject(source, old);
}

/* the icon that shows what the player is doing */
void SkinRenderer::drawPlayIcon()
{
  if (!playPauseBitmap)
    return;

  int offset;
  switch (state.playState)
  {
    case 1: offset = 0; break;   /* play */
    case 2: offset = 18; break;  /* stop */
    case 4: offset = 9; break;   /* pause */
    default: return;             /* nothing is shown when the player does nothing */
  }

  SkinBitmapHandle old = SkinSelectObject(source, playPauseBitmap);

  SkinBitBlt(buffer, 26, 28, 9, 9, source, offset, 0, SRCCOPY);

  /* the small mark next to the icon */
  if (state.playState == 1)
    SkinBitBlt(buffer, 24, 28, 3, 9, source, 36, 0, SRCCOPY);
  else
    SkinBitBlt(buffer, 24, 28, 2, 9, source, 27, 0, SRCCOPY);

  SkinSelectObject(source, old);
}

/*
  The row of the buttons of the transport.  The button that is pressed
  is drawn out of the lower half of the bitmap of the buttons.
*/
void SkinRenderer::drawButtonBar()
{
  if (!buttonsBitmap)
    return;

  SkinBitmapHandle old = SkinSelectObject(source, buttonsBitmap);

  /* the width of the parts of the bar */
  static const int start[5] = { 0, 23, 46, 69, 92 };
  static const int end[5] = { 23, 46, 69, 92, 114 };

  if (pressedButton < 0)
  {
    SkinBitBlt(buffer, 16, 88, 114, 18, source, 0, 0, SRCCOPY);
  }
  else
  {
    /* the part before the button that is pressed */
    SkinBitBlt(buffer, 16, 88, start[pressedButton], 18, source, 0, 0, SRCCOPY);
    /* the button that is pressed */
    SkinBitBlt(buffer, 16 + start[pressedButton], 88, end[pressedButton] - start[pressedButton],
               18, source, start[pressedButton], 18, SRCCOPY);
    /* the part after it */
    if (pressedButton != 4)
      SkinBitBlt(buffer, 16 + end[pressedButton], 88, 114 - end[pressedButton], 18,
                 source, end[pressedButton], 0, SRCCOPY);
  }

  SkinSelectObject(source, old);
}

/* the bar that shows the place of the song in the song */
void SkinRenderer::drawPositionBar()
{
  if (!positionBitmap)
    return;

  int position = (state.position * (248 - 29)) / 256;
  if (position < 0) position = 0;
  if (position > (248 - 29)) position = 248 - 29;

  SkinBitmapHandle old = SkinSelectObject(source, positionBitmap);

  /* the part of the bar that is behind the song */
  if (position)
    SkinBitBlt(buffer, 16, 72, position, 10, source, 0, 0, SRCCOPY);
  /* the handle of the bar */
  SkinBitBlt(buffer, 16 + position, 72, 29, 10, source, draggingPosition ? 278 : 248, 0, SRCCOPY);
  /* the part that is still to come */
  if (position != 248 - 29)
    SkinBitBlt(buffer, 16 + position + 29, 72, 248 - 29 - position, 10,
               source, position + 29, 0, SRCCOPY);

  SkinSelectObject(source, old);
}

/* the bar of the volume */
void SkinRenderer::drawVolumeBar()
{
  if (!volumeBitmap)
    return;

  int y = ((state.volume * 27) / 255) * 15;
  if (y < 0) y = 0;
  if (y > 27 * 15) y = 27 * 15;

  SkinBitmapHandle old = SkinSelectObject(source, volumeBitmap);

  SkinBitBlt(buffer, 107, 57, 68, 13, source, 0, y, SRCCOPY);

  int x = (state.volume * 51) / 255;
  if (x > 54) x = 54;
  if (x < 0) x = 0;
  SkinBitBlt(buffer, 107 + x, 58, 14, 11, source, draggingVolume ? 0 : 15, 422, SRCCOPY);

  SkinSelectObject(source, old);
}

/* the bar of the balance */
void SkinRenderer::drawBalanceBar()
{
  if (!balanceBitmap)
    return;

  int value = state.balance;
  int y = ((value < 0 ? -value : value) * 27) / 127 * 15;
  if (y < 0) y = 0;
  if (y > 27 * 15) y = 27 * 15;

  SkinBitmapHandle old = SkinSelectObject(source, balanceBitmap);

  SkinBitBlt(buffer, 177, 57, 38, 13, source, 9, y, SRCCOPY);

  int x = ((value * 12) / 127) + 12;
  if (x > 24) x = 24;
  if (x < 0) x = 0;
  SkinBitBlt(buffer, 177 + x, 58, 14, 11, source, draggingBalance ? 0 : 15, 422, SRCCOPY);

  SkinSelectObject(source, old);
}

/* the switch of the shuffle */
void SkinRenderer::drawShuffle()
{
  if (!shuffleRepeatBitmap)
    return;

  SkinBitmapHandle old = SkinSelectObject(source, shuffleRepeatBitmap);
  SkinBitBlt(buffer, 164, 89, 47, 15, source, 28, (state.shuffle ? 30 : 0) + (pressedShuffle ? 15 : 0),
             SRCCOPY);
  SkinSelectObject(source, old);
}

/* the switch of the repeat */
void SkinRenderer::drawRepeat()
{
  if (!shuffleRepeatBitmap)
    return;

  SkinBitmapHandle old = SkinSelectObject(source, shuffleRepeatBitmap);
  SkinBitBlt(buffer, 210, 89, 28, 15, source, 0, (state.repeat ? 30 : 0) + (pressedRepeat ? 15 : 0),
             SRCCOPY);
  SkinSelectObject(source, old);
}

/* the switches of the equalizer and of the playlist */
void SkinRenderer::drawEqPlButtons()
{
  if (!shuffleRepeatBitmap)
    return;

  SkinBitmapHandle old = SkinSelectObject(source, shuffleRepeatBitmap);

  int x = pressedEq ? 46 : 0;
  int y = state.eqOpen ? 12 : 0;
  SkinBitBlt(buffer, 219, 58, 23, 12, source, x, y + 61, SRCCOPY);

  x = pressedPl ? 46 : 0;
  y = state.plOpen ? 12 : 0;
  SkinBitBlt(buffer, 242, 58, 23, 12, source, x + 23, y + 61, SRCCOPY);

  SkinSelectObject(source, old);
}

/* the sign that shows if the song is in mono or in stereo */
void SkinRenderer::drawMonoStereo()
{
  if (!monoStereoBitmap)
    return;

  SkinBitmapHandle old = SkinSelectObject(source, monoStereoBitmap);
  SkinBitBlt(buffer, 212, 41, 28, 12, source, 29, state.monoStereo == 1 ? 0 : 12, SRCCOPY);
  SkinBitBlt(buffer, 239, 41, 29, 12, source, 0, state.monoStereo == 2 ? 0 : 12, SRCCOPY);
  SkinSelectObject(source, old);
}

/* the bitrate and the samplerate of the song */
void SkinRenderer::drawBitMixRate()
{
  if (!fontBitmap)
    return;

  int bitrate = state.bitrate;
  int mixrate = state.mixrate;

  SkinBitmapHandle old = SkinSelectObject(source, fontBitmap);

  if (bitrate >= 0)
  {
    if (bitrate / 10000)
    {
      if (bitrate / 100000)
        SkinBitBlt(buffer, 111, 43, 5, 6, source, ((bitrate / 100000) % 10) * 5, 6, SRCCOPY);
      else
        SkinBitBlt(buffer, 111, 43, 5, 6, source, 100, 12, SRCCOPY);
      SkinBitBlt(buffer, 116, 43, 5, 6, source, ((bitrate / 10000) % 10) * 5, 6, SRCCOPY);

      int column, row;
      getXYFromChar(L'C', &column, &row);
      SkinBitBlt(buffer, 121, 43, 5, 6, source, column, row, SRCCOPY);
    }
    else if (bitrate / 1000)
    {
      SkinBitBlt(buffer, 111, 43, 5, 6, source, ((bitrate / 1000) % 10) * 5, 6, SRCCOPY);
      SkinBitBlt(buffer, 116, 43, 5, 6, source, ((bitrate / 100) % 10) * 5, 6, SRCCOPY);

      int column, row;
      getXYFromChar(L'H', &column, &row);
      SkinBitBlt(buffer, 121, 43, 5, 6, source, column, row, SRCCOPY);
    }
    else
    {
      if (bitrate / 100)
        SkinBitBlt(buffer, 111, 43, 5, 6, source, ((bitrate / 100) % 10) * 5, 6, SRCCOPY);
      else
        SkinBitBlt(buffer, 111, 43, 5, 6, source, 100, 12, SRCCOPY);

      if (bitrate / 10)
        SkinBitBlt(buffer, 116, 43, 5, 6, source, ((bitrate / 10) % 10) * 5, 6, SRCCOPY);
      else
        SkinBitBlt(buffer, 116, 43, 5, 6, source, 100, 12, SRCCOPY);

      SkinBitBlt(buffer, 121, 43, 5, 6, source, (bitrate % 10) * 5, 6, SRCCOPY);
    }
  }

  if (mixrate >= 0)
  {
    if (mixrate / 10)
      SkinBitBlt(buffer, 156, 43, 5, 6, source, ((mixrate / 10) % 10) * 5, 6, SRCCOPY);
    else
      SkinBitBlt(buffer, 156, 43, 5, 6, source, 100, 12, SRCCOPY);

    SkinBitBlt(buffer, 161, 43, 5, 6, source, (mixrate % 10) * 5, 6, SRCCOPY);
  }

  SkinSelectObject(source, old);
}

/* the button that opens the files */
void SkinRenderer::drawEject()
{
  if (!buttonsBitmap)
    return;

  SkinBitmapHandle old = SkinSelectObject(source, buttonsBitmap);
  SkinBitBlt(buffer, 136, 89, 22, 16, source, 114, pressedEject ? 16 : 0, SRCCOPY);
  SkinSelectObject(source, old);
}

/*
  Makes the path of the shape of the window.

  The points of the region are in the coordinates of the window, with the
  origin in the top left corner, the same as the regions of the windows
  of the windows.  The layer of the window uses the origin in the bottom
  left corner, so the window layer turns the path over.
*/
CGPathRef SkinRenderer::createRegionPath() const
{
  if (!region.points || region.numPoints < 3)
    return NULL;

  CGMutablePathRef path = CGPathCreateMutable();
  if (!path)
    return NULL;

  for (int i = 0; i < region.numPoints; i++)
  {
    CGFloat x = region.points[i * 2];
    CGFloat y = region.points[i * 2 + 1];

    if (i == 0)
      CGPathMoveToPoint(path, NULL, x, y);
    else
      CGPathAddLineToPoint(path, NULL, x, y);
  }

  CGPathCloseSubpath(path);
  return path;
}

/* ------------------------------------------------------------------ */
/* The window                                                          */
/* ------------------------------------------------------------------ */

void SkinRenderer::paint(SkinDCHandle dc)
{
  if (!loaded || !buffer || !dc)
    return;

  SkinBitBlt(dc, 0, 0, SKIN_WINDOW_WIDTH, SKIN_WINDOW_HEIGHT, buffer, 0, 0, SRCCOPY);
}

/* ------------------------------------------------------------------ */
/* The mouse                                                           */
/* ------------------------------------------------------------------ */

/*
  The place of the action of the mouse.

  The places are the ones of the client: the buttons of the title bar are
  at 244, 254 and 264, the row of the buttons of the transport is at 15,
  87, the bar of the volume is at 107, 58, and so on.  The borders of the
  places belong to them, the same as in the client.
*/
int SkinRenderer::hitTest(int x, int y) const
{
  /*
    A window that is rolled up into a bar has the buttons of the
    transport and the place of the song in its bar of the title, the
    same way the client of windows does it.
  */
  if (state.windowShade)
  {
    /*
      The buttons of the transport of a window that is rolled up are at
      the place the skin of the classic window has them: they are five
      buttons of nine or ten pixels at the right of the bar of the title.
    */
    if (x >= 167 && x <= 224 && y >= 2 && y <= 11)
    {
      int which = 5 - (x < 215) - (x < 204) - (x < 195) - (x < 186) - (x < 176);
      if (which >= 0 && which < SKIN_BUTTON_COUNT)
        return SKIN_ACTION_BUTTON + which;
    }

    /* the button that opens the files */
    if (x >= 215 && x <= 225 && y >= 3 && y <= 12)
      return SKIN_ACTION_EJECT;

    if (x >= 228 && x <= 242 && y >= 3 && y <= 12)
      return SKIN_ACTION_POSITION;
  }

  /* the buttons of the title bar */
  if (x >= 264 && x <= 272 && y >= 3 && y <= 12)
    return SKIN_ACTION_CLOSE;
  if (x >= 244 && x <= 253 && y >= 3 && y <= 12)
    return SKIN_ACTION_MINIMIZE;
  if (x >= 254 && x <= 262 && y >= 3 && y <= 12)
    return SKIN_ACTION_SHADE;
  if (x >= 5 && x <= 17 && y >= 3 && y <= 13)
    return SKIN_ACTION_MENU;

  /*
    The clutter bar: the little row of buttons at the left of the window
    that has the options of the player in it.
  */
  if (!state.windowShade && x >= 11 && x <= 18 && y >= 24 && y <= 62)
  {
    int which;
    if (y < 32)
      which = 0;   /* the options of the player */
    else if (y < 40)
      which = 1;   /* the window that is always in front */
    else if (y < 48)
      which = 2;   /* the information of the song */
    else if (y < 56)
      which = 3;   /* the window that is twice the size */
    else
      which = 4;   /* the sound of the player */

    return SKIN_ACTION_CLUTTER + which;
  }

  /* the row of the buttons of the transport */
  if (x >= 15 && x <= 130 && y >= 87 && y <= 106)
  {
    int which = 4 - (x < 107) - (x < 84) - (x < 60) - (x < 38);
    return SKIN_ACTION_BUTTON + which;
  }

  /* the bar of the volume */
  if (x >= 107 && x <= 175 && y >= 58 && y <= 66)
    return SKIN_ACTION_VOLUME;

  /* the bar of the balance */
  if (x >= 177 && x <= 215 && y >= 58 && y <= 66)
    return SKIN_ACTION_BALANCE;

  /* the bar of the place in the song */
  if (x >= 18 && x <= 263 && y >= 73 && y <= 81)
    return SKIN_ACTION_POSITION;

  /*
    The time of the song.  A click on it changes the time that is gone
    into the time that is left, the same way the client of windows does
    it.  The place of it in a window that is rolled up into a bar is the
    place the client of windows has it.
  */
  if ((!state.windowShade && x >= 36 && x <= 96 && y >= 26 && y <= 39) ||
      (state.windowShade && x >= 129 && x <= 157 && y >= 3 && y <= 9))
    return SKIN_ACTION_TIME;

  /*
    The place of the visualiser of the sound.  A click on it changes the
    way it shows the sound, the same way the client of windows does it.
  */
  if (!state.windowShade && x >= 24 && x < 100 && y >= 43 && y < 59)
    return SKIN_ACTION_ANALYSER;

  /* the switch of the shuffle */
  if (x >= 165 && x <= 209 && y >= 90 && y <= 102)
    return SKIN_ACTION_SHUFFLE;

  /* the switch of the repeat */
  if (x >= 210 && x <= 239 && y >= 90 && y <= 102)
    return SKIN_ACTION_REPEAT;

  /* the button that opens the files */
  if (x >= 136 && x <= 158 && y >= 89 && y <= 105)
    return SKIN_ACTION_EJECT;

  /*
    The little light in the corner of the window.  A click on it opens the
    window that says what this player is, the same way the client of
    windows does it.
  */
  if (!state.windowShade && x >= 253 && x <= 265 && y >= 91 && y <= 105)
    return SKIN_ACTION_ABOUT;

  /* the switches of the equalizer and of the playlist */
  if (x >= 219 && x <= 242 && y >= 58 && y <= 70)
    return SKIN_ACTION_EQ;
  if (x >= 242 && x <= 265 && y >= 58 && y <= 70)
    return SKIN_ACTION_PL;

  /* the title bar drags the window */
  if (y < 14)
    return SKIN_ACTION_DRAG;

  /*
    The easy move lets the window be taken from any place of it that is
    not a button of it, the same way the client of windows does it.  The
    place of the name of the song is left out of it, for the name of the
    song is taken with the mouse there.
  */
  if (state.easyMove && !(x >= 117 && x <= 266 && y >= 24 && y <= 35))
    return SKIN_ACTION_DRAG;

  return SKIN_ACTION_NONE;
}

void SkinRenderer::mouseEvent(int x, int y, int type, int flags)
{
  handleMouse(x, y, type, flags);
}

void SkinRenderer::handleMouse(int x, int y, int type, int flags)
{
  mouseX = x;
  mouseY = y;
  mouseType = type;
  mouseFlags = flags;

  int action = hitTest(x, y);

  /* the mouse is held down */
  bool held = (type == 1) || (type == 0 && (flags & MK_LBUTTON));

  /* the bars that are dragged keep the mouse */
  if (type == 1)
  {
    if (action == SKIN_ACTION_VOLUME)
    {
      draggingVolume = true;

      /*
        The handle of the bar stays under the mouse when the mouse is on
        it, the same way as in the client of windows.  Otherwise the
        handle comes under the mouse.
      */
      int vs = 107 + (state.volume * 51) / 255;
      if (x < vs + 15 && x >= vs)
        dragOffset = x - vs;
      else
        dragOffset = 7;
    }
    else if (action == SKIN_ACTION_BALANCE)
    {
      draggingBalance = true;

      int vs = 177 + 12 + (state.balance * 12) / 127;
      if (x < vs + 15 && x >= vs)
        dragOffset = x - vs;
      else
        dragOffset = 7;
    }
    else if (action == SKIN_ACTION_POSITION)
    {
      draggingPosition = true;

      if (state.windowShade)
      {
        /* the bar of the place is small in a window that is rolled up */
        dragOffset = 0;
      }
      else
      {
        /*
          The handle of the bar stays under the mouse when the mouse is
          on it, the same way as in the client of windows.  Otherwise the
          handle comes under the mouse.
        */
        int position = (state.position * (248 - 29)) / 256;
        int handle = 16 + position;
        if (x >= handle - 1 && x <= handle + 29)
          dragOffset = x - handle;
        else
          dragOffset = 14;
      }
    }
  }

  if (type == -1)
  {
    /*
      The bar of the balance goes back to the middle when the mouse comes
      up near it, the same way the client of windows does it.
    */
    if (draggingBalance)
    {
      if (state.balance < 27 && state.balance > -27)
      {
        state.balance = 0;
        drawBalanceBar();
      }
    }

    draggingVolume = false;
    draggingBalance = false;
    draggingPosition = false;
  }

  /*
    The name of the song can be taken with the mouse and dragged, the
    same way the client of windows does it: the text follows the mouse
    and the scroll of it waits a while after the mouse let it go.
  */
  if (type == 1 && x >= 117 && x <= 266 && y >= 24 && y <= 35)
  {
    draggingSongName = true;
    songNameDragX = x;
    return;
  }

  if (draggingSongName)
  {
    if (type == 0)
    {
      songScrollPosition -= (x - songNameDragX);
      songNameDragX = x;
      drawSongName();
    }
    else if (type == -1)
    {
      draggingSongName = false;

      /* the scroll of the name waits a while before it goes on */
      songScrollPause = 10;
    }
    return;
  }

  /* the buttons of the transport have their own range of codes */
  if (action >= SKIN_ACTION_BUTTON && action < SKIN_ACTION_BUTTON + SKIN_BUTTON_COUNT)
  {
    int which = action - SKIN_ACTION_BUTTON;
    if (held)
    {
      if (pressedButton != which)
      {
        pressedButton = which;

        /*
          The bar of a window that is rolled up has no buttons of the
          transport that can be pressed, the same way as in the client of
          windows.
        */
        if (!state.windowShade)
          drawButtonBar();
      }
    }
    else if (pressedButton >= 0)
    {
      pressedButton = -1;

      if (!state.windowShade)
        drawButtonBar();
    }
    return;
  }

  /*
    The mouse is not over the row of the buttons of the transport, so the
    button that is pressed goes back, the same way as in the client of
    windows.
  */
  if (pressedButton >= 0)
  {
    pressedButton = -1;
    drawButtonBar();
  }

  /*
    The bars that are dragged follow the mouse, also when it leaves them,
    the same way as in the client of windows.
  */
  if (draggingPosition)
  {
    int value;
    if (state.windowShade)
    {
      /* the place of the song is in the little bar of the rolled up window */
      value = (x - 228) * (257 - 29 - 10) / 13;
    }
    else
    {
      value = x - dragOffset - 17;
    }

    if (value < 0) value = 0;
    if (value > 257 - 29 - 10) value = 257 - 29 - 10;
    state.position = (value * 256) / (257 - 29 - 10);

    if (state.windowShade)
      drawShadeBar();
    else
      drawPositionBar();
  }
  else if (draggingVolume)
  {
    int value = (x - dragOffset - 107) * 255 / 51;
    if (value < 0) value = 0;
    if (value > 255) value = 255;
    state.volume = value;
    drawVolumeBar();
  }
  else if (draggingBalance)
  {
    int value = x - dragOffset - 177;
    if (value < 0) value = 0;
    if (value > 24) value = 24;
    value -= 12;
    if (!(flags & MK_SHIFT))
    {
      if (value < 2 && value > -2)
        value = 0;
    }
    value = value * 127 / 12;
    state.balance = value;
    drawBalanceBar();
  }

  /*
    The buttons of the clutter bar are held down while the mouse is on
    them, the same way the client of windows holds them down.
  */
  if (action >= SKIN_ACTION_CLUTTER && action < SKIN_ACTION_CLUTTER + 5)
  {
    int which = action - SKIN_ACTION_CLUTTER;

    if (held)
    {
      if (state.pressedClutter != which)
      {
        state.pressedClutter = which;
        drawClutterBar();
      }
    }
    else if (state.pressedClutter >= 0)
    {
      state.pressedClutter = -1;
      drawClutterBar();
    }

    return;
  }

  switch (action)
  {
    case SKIN_ACTION_SHUFFLE:
      if (held)
      {
        if (!pressedShuffle)
        {
          pressedShuffle = true;
          drawShuffle();
        }
      }
      else if (type == -1)
      {
        pressedShuffle = false;
        state.shuffle = !state.shuffle;
        drawShuffle();
      }
      break;

    case SKIN_ACTION_REPEAT:
      if (held)
      {
        if (!pressedRepeat)
        {
          pressedRepeat = true;
          drawRepeat();
        }
      }
      else if (type == -1)
      {
        pressedRepeat = false;
        state.repeat = !state.repeat;
        drawRepeat();
      }
      break;

    case SKIN_ACTION_EQ:
      if (held)
      {
        if (!pressedEq)
        {
          pressedEq = true;
          drawEqPlButtons();
        }
      }
      else if (type == -1)
      {
        pressedEq = false;
        state.eqOpen = !state.eqOpen;
        drawEqPlButtons();
      }
      break;

    case SKIN_ACTION_PL:
      if (held)
      {
        if (!pressedPl)
        {
          pressedPl = true;
          drawEqPlButtons();
        }
      }
      else if (type == -1)
      {
        pressedPl = false;
        state.plOpen = !state.plOpen;
        drawEqPlButtons();
      }
      break;

    case SKIN_ACTION_EJECT:
      if (held)
      {
        if (!pressedEject)
        {
          pressedEject = true;
          drawEject();
        }
      }
      else if (type == -1)
      {
        pressedEject = false;
        drawEject();
      }
      break;

    case SKIN_ACTION_ANALYSER:
      /*
        A click on the visualiser changes the way it shows the sound: the
        bands of the spectrum, the shape of the sound, and nothing at
        all, the same way the client of windows does it.  It only changes
        while the sound plays, the same way there too.
      */
      if (type == 1 && state.playState != 2)
      {
        state.analyserMode++;
        if (state.analyserMode > 2)
          state.analyserMode = 0;

        drawSpectrum(buffer, 24, 43, 76, 16, true);
      }
      break;

    default:
      /*
        The mouse is not over any of the buttons, so the ones that are
        pressed go back.
      */
      if (pressedShuffle)
      {
        pressedShuffle = false;
        drawShuffle();
      }
      if (pressedRepeat)
      {
        pressedRepeat = false;
        drawRepeat();
      }
      if (pressedEq)
      {
        pressedEq = false;
        drawEqPlButtons();
      }
      if (pressedPl)
      {
        pressedPl = false;
        drawEqPlButtons();
      }
      if (pressedEject)
      {
        pressedEject = false;
        drawEject();
      }
      if (state.pressedClutter >= 0)
      {
        state.pressedClutter = -1;
        drawClutterBar();
      }
      break;
  }
}
