/*
  The window of the playlist of the player.

  The window is drawn out of the bitmap of the skin, with a font.
*/

#include "skin_playlist_window.h"

#include "skin_cursor.h"
#include "skin_files.h"
#include "skin_menu.h"

#include "../playback/tag.h"
#include "../text.h"

#include <stdio.h>
#include <string.h>

#include <chrono>

/*
  AppKit drags in the Carbon scheduler header, which typedefs ThreadID.
  The api layer has a class of the same name, so the Carbon one is
  renamed while the AppKit headers are read.
*/
#define ThreadID CarbonThreadID
#import <AppKit/AppKit.h>
#undef ThreadID

/* the buttons that are held down */

/* the places of the pieces of the bitmap of the playlist */
#define PLAYLIST_TITLE_ACTIVE   0
#define PLAYLIST_TITLE_INACTIVE 21
#define PLAYLIST_TITLE_MIDDLE  26
#define PLAYLIST_TITLE_TILE   127
#define PLAYLIST_TITLE_RIGHT  153

/* the pieces of the bar of a window of the list that is rolled up */
#define PLAYLIST_SHADE_ACTIVE   57
#define PLAYLIST_SHADE_INACTIVE 42
#define PLAYLIST_SHADE_LEFT     72
#define PLAYLIST_SHADE_TILE     72
#define PLAYLIST_SHADE_RIGHT    99
#define PLAYLIST_SHADE_TILE_ROW 57

/* the buttons of the bar of a window of the list */
#define PLAYLIST_BUTTON_CLOSE   167
#define PLAYLIST_BUTTON_SHADE   158
#define PLAYLIST_BUTTON_UNSHADE 128
#define PLAYLIST_SIDE_LEFT     0
#define PLAYLIST_SIDE_RIGHT    31
#define PLAYLIST_SIDE_EDGE     44
#define PLAYLIST_SIDE_TOP      42
#define PLAYLIST_SCROLL_TRACK  36
#define PLAYLIST_SCROLL_THUMB  52
#define PLAYLIST_SCROLL_THUMB_Y 53
#define PLAYLIST_BOTTOM_LEFT   0
#define PLAYLIST_BOTTOM_TOP    72
#define PLAYLIST_BOTTOM_MIDDLE 179
#define PLAYLIST_BOTTOM_RIGHT  126

/*
  The colours of the list of the client of windows, for a skin that has
  no pledit.txt of its own: the text of the songs is green, the song
  that plays is white, the background of the list is black and the song
  that is chosen has a blue background.
*/
static const SkinColor kDefaultColorNormal = 0xFF00FF00;
static const SkinColor kDefaultColorCurrent = 0xFFFFFFFF;
static const SkinColor kDefaultColorBackground = 0xFF000000;
static const SkinColor kDefaultColorSelected = 0xFFC60000;

/* the buttons of the transport of the playlist */
#define PLAYLIST_BUTTON_PREVIOUS 0
#define PLAYLIST_BUTTON_PLAY     1
#define PLAYLIST_BUTTON_PAUSE    2
#define PLAYLIST_BUTTON_STOP     3
#define PLAYLIST_BUTTON_NEXT     4
#define PLAYLIST_BUTTON_EJECT    5

/*
  The buttons at the bottom of the window, and the stack of the things
  that they can do.  The stack grows above the button, and every thing
  of it is eighteen pixels high.  The places of the pieces of the bitmap
  are the ones the client of windows uses.
*/
#define PLAYLIST_BUTTON_HEIGHT  18
#define PLAYLIST_BUTTON_WIDTH   22

#define PLAYLIST_ADD_X          14
#define PLAYLIST_REMOVE_X       43
#define PLAYLIST_SELECT_X       72
#define PLAYLIST_MISC_X         101
#define PLAYLIST_LIST_X         (-44)

/* the piece of the bitmap of the border at the left of the stack */
#define PLAYLIST_FLYOUT_BORDER_ADD    48
#define PLAYLIST_FLYOUT_BORDER_REMOVE 100
#define PLAYLIST_FLYOUT_BORDER_SELECT 150
#define PLAYLIST_FLYOUT_BORDER_MISC   200
#define PLAYLIST_FLYOUT_BORDER_LIST   250

/* the piece of the bitmap of the things the buttons can do */
#define PLAYLIST_FLYOUT_ADD    0
#define PLAYLIST_FLYOUT_REMOVE 54
#define PLAYLIST_FLYOUT_SELECT 104
#define PLAYLIST_FLYOUT_MISC   154
#define PLAYLIST_FLYOUT_LIST   204

/* the height of the row of the thing that is above the others */
#define PLAYLIST_FLYOUT_ROW  111
#define PLAYLIST_FLYOUT_ROW2 130
#define PLAYLIST_FLYOUT_ROW3 149
#define PLAYLIST_FLYOUT_ROW4 168

/*
  The time of the moment, in milliseconds.  It tells whether the songs of
  the list are chosen twice.
*/
static unsigned long nowMilliseconds()
{
  return (unsigned long)std::chrono::duration_cast<std::chrono::milliseconds>(
           std::chrono::steady_clock::now().time_since_epoch()).count();
}

SkinPlaylistWindow::SkinPlaylistWindow()
  : listOffset(0),
    plBitmap(0),
    source(0),
    playlist(nullptr),
    playback(nullptr),
    colorNormal(kDefaultColorNormal),
    colorCurrent(kDefaultColorCurrent),
    colorBackground(kDefaultColorBackground),
    colorSelected(kDefaultColorSelected),
    font(0),
    fontHeight(13),
    renderer(0),
    pressedClose(false),
    pressedShade(false),
    shaded(false),
    unrolledHeight(PLAYLIST_WINDOW_HEIGHT),
    draggingScrollBar(false),
    flyoutButton(BUTTON_NONE),
    flyoutOption(-1),
    oldSchoolButtons(false),
    freeSize(false),
    resizing(false),
    resizeX(0),
    resizeY(0),
    resizeWidth(0),
    resizeHeight(0),
    lastClickX(-1),
    lastClickY(-1),
    lastClickTime(0),
    draggingSong(false),
    draggingIndex(-1),
    draggingTo(-1),
    draggingOffset(0),
    anchorIndex(-1),
    shiftSelection(false),
    onAction(nullptr),
    actionContext(nullptr),
    onClose(nullptr),
    closeContext(nullptr),
    onAddFiles(nullptr),
    addFilesContext(nullptr),
    onAddFolder(nullptr),
    addFolderContext(nullptr),
    onAddURL(nullptr),
    addURLContext(nullptr)
{
  wcscpy(fontName, L"Arial");

  source = SkinCreateCompatibleDC(0);
}

SkinPlaylistWindow::~SkinPlaylistWindow()
{
  unload();
}

/*
  The bitmap of the playlist and the font of the songs are let go, for
  the skin of the player has been changed.
*/
void SkinPlaylistWindow::unload()
{
  if (font)
  {
    SkinDeleteObjectFont(font);
    font = 0;
  }

  if (plBitmap)
  {
    SkinDeleteObject(plBitmap);
    plBitmap = 0;
  }
}

bool SkinPlaylistWindow::load(const wchar_t *directory, const wchar_t *builtinDirectory)
{
  if (plBitmap)
    return true;

  plBitmap = LoadSkinBitmap(directory, builtinDirectory, "pledit.bmp");
  if (!plBitmap)
    plBitmap = LoadSkinBitmap(directory, builtinDirectory, "PLEDIT.BMP");
  if (!plBitmap)
    return false;

  SkinSelectObject(source, plBitmap);

  /*
    The colours and the font of the songs come out of the skin.  A skin
    that has no pledit.txt of its own has the colours of the client of
    windows, so the colours of the skin that was in use before are put
    back to those before they are read.
  */
  colorNormal = kDefaultColorNormal;
  colorCurrent = kDefaultColorCurrent;
  colorBackground = kDefaultColorBackground;
  colorSelected = kDefaultColorSelected;
  wcscpy(fontName, L"Arial");

  LoadPlaylistStyle(directory, builtinDirectory, &colorNormal, &colorCurrent,
                    &colorBackground, &colorSelected, fontName,
                    (int)(sizeof(fontName) / sizeof(fontName[0])));

  /* the font of the songs, the height of it is the height of a song */
  applySettings();

  return true;
}

/*
  The settings of the way the list of the songs is written are taken:
  the size of the font of the names of the songs and the font itself.
*/
void SkinPlaylistWindow::applySettings()
{
  const SkinState *state = renderer ? renderer->getState() : nullptr;

  int size = 12;
  const wchar_t *name = fontName;

  if (state)
  {
    size = state->playlistFontSize;
    if (state->playlistCustomFont && state->playlistFontName[0])
      name = state->playlistFontName;
  }

  if (size < 6)
    size = 6;
  if (size > 40)
    size = 40;

  if (font)
  {
    SkinDeleteObjectFont(font);
    font = 0;
  }

  font = SkinCreateFont(-size, 0, 0, 0, 400, 0, 0, 0, 0, 0, 0, 0, 0, name);
  if (font)
  {
    SkinFontHandle old = SkinSelectObjectFont(source, font);
    SkinTextMetric metric;
    if (SkinGetTextMetrics(source, &metric) == 0 && metric.tmHeight > 0)
      fontHeight = metric.tmHeight;
    SkinSelectObjectFont(source, old);
  }
}

/*
  The names of the songs are written from the right to the left, the
  same way the client of windows writes them there.
*/
bool SkinPlaylistWindow::isRightToLeft() const
{
  const SkinState *state = renderer ? renderer->getState() : nullptr;
  if (!state)
    return false;

  /* 2 is from the right to the left, 1 is from the left to the right */
  return state->playlistDirection == 2;
}

/*
  The songs of the list are made bigger or smaller.
*/
void SkinPlaylistWindow::setFontHeight(int height)
{
  if (height < 6)
    height = 6;
  if (height > 40)
    height = 40;

  if (height == fontHeight)
    return;

  if (font)
    SkinDeleteObjectFont(font);

  fontHeight = height;

  font = SkinCreateFont(-height, 0, 0, 0, 400, 0, 0, 0, 0, 0, 0, 0, 0, fontName);

  /* the size of the font is kept, with the new size of them */
  songsChanged();
}

/*
  The bitmap of the playlist is read out of the skin again, for the skin
  of the player has been changed.
*/
bool SkinPlaylistWindow::reload(const wchar_t *directory, const wchar_t *builtinDirectory)
{
  unload();

  return load(directory, builtinDirectory);
}

/*
  The number of the songs that the window shows at once.
*/
int SkinPlaylistWindow::visibleSongs() const
{
  int rows = (height - PLAYLIST_BOTTOM_HEIGHT - PLAYLIST_TITLE_HEIGHT - 2) / fontHeight;
  if (rows < 1)
    rows = 1;

  return rows;
}

/*
  The songs of the list have changed, so the window is drawn again and
  the place of the list is brought back into the list.
*/
void SkinPlaylistWindow::songsChanged()
{
  if (playlist)
  {
    int count = playlist->getCount();
    if (listOffset > count - visibleSongs())
      listOffset = count - visibleSongs();
    if (listOffset < 0)
      listOffset = 0;
  }

  refresh();
}

void SkinPlaylistWindow::paint(SkinDCHandle dc)
{
  if (!plBitmap)
    return;

  SkinBitmapHandle old = SkinSelectObject(source, plBitmap);

  /*
    A window that is rolled up into a bar shows only the bar of its
    title, with the name of the song that plays on it.
  */
  if (shaded)
  {
    drawShadeBar(dc);
    SkinSelectObject(source, old);
    return;
  }

  drawTitleBar(dc);
  drawList(dc);
  drawBottom(dc);
  drawScrollBar(dc);
  drawTimes(dc);
  drawMiniAnalyser(dc);

  /* the stack of the things that a button of the bottom can do is over
     the list of the songs */
  drawFlyout(dc);

  SkinSelectObject(source, old);
}

/*
  The bar of a window of the list that is rolled up.  It is made of the
  pieces of the bitmap of the skin, and the name of the song that plays
  is written on it.
*/
void SkinPlaylistWindow::drawShadeBar(SkinDCHandle dc)
{
  int state = (active || !dimTitleBar) ? PLAYLIST_SHADE_ACTIVE : PLAYLIST_SHADE_INACTIVE;

  /* the left of the bar */
  SkinBitBlt(dc, 0, 0, 25, 14, source, PLAYLIST_SHADE_LEFT, PLAYLIST_SHADE_INACTIVE, SRCCOPY);

  /* the middle of the bar is repeated as often as it is needed */
  int at = 25;
  int count = (width - 50) / 25;
  count--;

  while (count-- > 0)
  {
    SkinBitBlt(dc, at, 0, 25, 14, source, PLAYLIST_SHADE_TILE, PLAYLIST_SHADE_TILE_ROW, SRCCOPY);
    at += 25;
  }

  /* the right of the bar */
  count = (width - 50) % 25;
  if (count)
  {
    SkinStretchBlt(dc, at, 0, count, 14, source, PLAYLIST_SHADE_TILE, PLAYLIST_SHADE_TILE_ROW,
                   24, 14, SRCCOPY);
    at += count;
  }

  SkinBitBlt(dc, at, 0, 50, 14, source, PLAYLIST_SHADE_RIGHT, state, SRCCOPY);

  /* the name of the song that plays is written on the bar */
  if (playlist)
  {
    int current = playlist->getCurrent();
    std::wstring name;

    if (current >= 0 && current < playlist->getCount())
      name = playlist->getTitle(current);
    else
      name = L"No file selected";

    drawBarText(dc, name.c_str());
  }

  /* the buttons of the bar */
  SkinBitBlt(dc, width - 11, 3, 9, 9, source, PLAYLIST_BUTTON_CLOSE, 3, SRCCOPY);
  SkinBitBlt(dc, width - 20, 3, 9, 9, source, PLAYLIST_BUTTON_UNSHADE, 3, SRCCOPY);
}

/*
  The name of the song is written on the bar of a window that is rolled
  up, with the font of the skin.
*/
void SkinPlaylistWindow::drawBarText(SkinDCHandle dc, const wchar_t *text)
{
  const int left = 4;
  const int right = width - 29;
  const int top = 2;

  if (!text || !text[0])
    return;

  /* the name of the song is written with the font of the list */
  SkinFontHandle oldFont = SkinSelectObjectFont(dc, font);
  SkinSetTextColor(dc, colorNormal);

  SkinRect rect;
  rect.left = left;
  rect.top = top;
  rect.right = right;
  rect.bottom = top + 12;

  SkinDrawText(dc, text, -1, &rect, TA_LEFT);

  SkinSelectObjectFont(dc, oldFont);
}

/*
  The window of the list rolls up into a bar, or it comes back from the
  bar.
*/
void SkinPlaylistWindow::toggleShade()
{
  int oldHeight = getHeight();

  shaded = !shaded;

  /* the height that the window has when it is not rolled up is kept */
  if (shaded)
    unrolledHeight = oldHeight;

  int newHeight = shaded ? PLAYLIST_SHADE_HEIGHT : unrolledHeight;

  /*
    The windows of the player that are put against the bottom of this
    one are put against it again, the same way the client of windows
    does it.  It is told before the window is made another size, for
    the windows that are put against it were put against the place it
    had before.
  */
  if (onSizeChanged)
    onSizeChanged(sizeChangedContext, hwnd, newHeight - oldHeight);

  if (shaded)
    setSize(width, PLAYLIST_SHADE_HEIGHT);
  else
    setSize(width, unrolledHeight);

  refresh();
}

/*
  The title bar of the window.  It is made of the pieces of the bitmap of
  the skin, the middle of it is repeated as often as it is needed.
*/
void SkinPlaylistWindow::drawTitleBar(SkinDCHandle dc)
{
  /*
    The bar of the title is dimmed when the window is not in front, the
    same way the client of windows dims it.  The dimming is only done
    when the option of it is on.
  */
  int state = (active || !dimTitleBar) ? PLAYLIST_TITLE_ACTIVE : PLAYLIST_TITLE_INACTIVE;
  int at = 0;

  SkinBitBlt(dc, at, 0, 25, 20, source, 0, state, SRCCOPY);
  at += 25;

  int count = (width - 25 - 25 - 100) / 25;
  if (count)
  {
    if (count & 1)
    {
      SkinBitBlt(dc, at, 0, 12, 20, source, PLAYLIST_TITLE_TILE, state, SRCCOPY);
      at += 12;
    }

    count /= 2;
    while (count-- > 0)
    {
      SkinBitBlt(dc, at, 0, 25, 20, source, PLAYLIST_TITLE_TILE, state, SRCCOPY);
      at += 25;
    }
  }

  SkinBitBlt(dc, at, 0, 100, 20, source, PLAYLIST_TITLE_MIDDLE, state, SRCCOPY);
  at += 100;

  count = (width - 25 - 25 - 100) / 25;
  if (count)
  {
    if (count & 1)
    {
      SkinBitBlt(dc, at, 0, 13, 20, source, PLAYLIST_TITLE_TILE, state, SRCCOPY);
      at += 13;
    }

    count /= 2;
    while (count-- > 0)
    {
      SkinBitBlt(dc, at, 0, 25, 20, source, PLAYLIST_TITLE_TILE, state, SRCCOPY);
      at += 25;
    }
  }

  count = (width - 25 - 25 - 100) % 25;
  if (count)
  {
    SkinStretchBlt(dc, at, 0, count, 20, source, PLAYLIST_TITLE_TILE, state, 25, 20, SRCCOPY);
    at += count;
  }

  SkinBitBlt(dc, at, 0, 25, 20, source, PLAYLIST_TITLE_RIGHT, state, SRCCOPY);

  /* the button that rolls the window up into a bar */
  SkinBitBlt(dc, width - 20, 3, 9, 9, source, PLAYLIST_BUTTON_SHADE, 3, SRCCOPY);
}

/*
  The list of the songs.  The sides of the list come out of the bitmap of
  the skin, and the songs themselves are written on the background of the
  skin.
*/
/*
  The name of a song is shortened when it is longer than the place it is
  written in.
*/
static void ShortenText(SkinDCHandle dc, std::wstring &text, int room)
{
  if (text.empty() || room <= 0)
    return;

  SkinPoint size;
  SkinGetTextExtentPoint(dc, text.c_str(), -1, &size);
  if (size.x <= room)
    return;

  int length = (int)text.size();
  while (length > 0)
  {
    int keep = length - 3;
    if (keep < 0)
      keep = 0;

    std::wstring shortened = text.substr(0, keep) + L"...";

    SkinGetTextExtentPoint(dc, shortened.c_str(), -1, &size);
    if (size.x <= room)
    {
      text = shortened;
      return;
    }

    length = keep;
  }

  text = L"...";
}

void SkinPlaylistWindow::drawList(SkinDCHandle dc)
{
  int bottom = height - PLAYLIST_BOTTOM_HEIGHT;
  int at = PLAYLIST_TITLE_HEIGHT;

  /* the sides of the list */
  int count = (bottom - PLAYLIST_TITLE_HEIGHT) / 29;
  while (count-- > 0)
  {
    SkinBitBlt(dc, 0, at, 12, 29, source, PLAYLIST_SIDE_LEFT, PLAYLIST_SIDE_TOP, SRCCOPY);
    SkinBitBlt(dc, width - 20, at, 5, 29, source, PLAYLIST_SIDE_RIGHT, PLAYLIST_SIDE_TOP, SRCCOPY);
    SkinBitBlt(dc, width - 7, at, 7, 29, source, PLAYLIST_SIDE_EDGE, PLAYLIST_SIDE_TOP, SRCCOPY);
    at += 29;
  }

  count = (bottom - PLAYLIST_TITLE_HEIGHT) % 29;
  if (count)
  {
    SkinStretchBlt(dc, 0, at, 12, count, source, PLAYLIST_SIDE_LEFT, PLAYLIST_SIDE_TOP, 12, 29, SRCCOPY);
    SkinStretchBlt(dc, width - 20, at, 5, count, source, PLAYLIST_SIDE_RIGHT, PLAYLIST_SIDE_TOP, 5, 29, SRCCOPY);
    SkinStretchBlt(dc, width - 7, at, 7, count, source, PLAYLIST_SIDE_EDGE, PLAYLIST_SIDE_TOP, 7, 29, SRCCOPY);
  }

  /* the background of the songs */
  SkinBrushHandle brush = SkinCreateSolidBrush(colorBackground);
  if (brush)
  {
    SkinBrushHandle old = SkinSelectObjectBrush(dc, brush);
    SkinRectangle(dc, PLAYLIST_LIST_LEFT, PLAYLIST_TITLE_HEIGHT,
                  width - PLAYLIST_LIST_RIGHT, bottom);
    SkinSelectObjectBrush(dc, old);
    SkinDeleteObjectBrush(brush);
  }

  if (!playlist)
    return;

  /* the font of the songs */
  if (!font)
    return;

  SkinFontHandle oldFont = SkinSelectObjectFont(dc, font);

  int rows = visibleSongs();
  for (int i = 0; i < rows; i++)
  {
    int index = listOffset + i;
    int y = PLAYLIST_LIST_TOP + i * fontHeight;

    bool selected = playlist->isSelected(index);
    bool current = (playlist->getCurrent() == index);

    /* the background of the song */
    SkinBrushHandle row = SkinCreateSolidBrush(selected ? colorSelected : colorBackground);
    if (row)
    {
      SkinBrushHandle old = SkinSelectObjectBrush(dc, row);
      SkinRectangle(dc, PLAYLIST_LIST_LEFT, y, width - PLAYLIST_LIST_RIGHT, y + fontHeight);
      SkinSelectObjectBrush(dc, old);
      SkinDeleteObjectBrush(row);
    }

    const wchar_t *title = playlist->getTitle(index);

    /* the rows that are not songs of the list are written empty */
    bool hasSong = title != nullptr;
    if (!title)
      title = L"";

    /* the time of the song is at the right of the list */
    wchar_t time[32];
    time[0] = 0;
    int length = playlist->getLength(index);
    if (length >= 0)
    {
      int minutes = length / 60;
      int seconds = length % 60;
      swprintf(time, sizeof(time) / sizeof(time[0]), L"%d:%02d", minutes, seconds);
    }

    SkinPoint size;
    int timeWidth = 0;
    if (time[0])
    {
      SkinGetTextExtentPoint(dc, time, -1, &size);
      timeWidth = size.x + 6;
    }

    SkinSetTextColor(dc, current ? colorCurrent : colorNormal);

    /*
      The names of the songs are written from the right to the left when
      the way of the list is that.
    */
    bool rightToLeft = isRightToLeft();

    /*
      The number of the song is written in front of its name, the same
      way the client of windows writes it there.  The number is as wide as
      the largest number of the list.
    */
    std::wstring text;
    if (hasSong && playback && playback->isShowNumbers())
    {
      int digits = 1;
      for (int size = playlist->getCount(); size >= 10; size /= 10)
        digits++;

      wchar_t number[32];
      if (playback->isZeroPadNumbers())
        swprintf(number, sizeof(number) / sizeof(number[0]), L"%0*d. ", digits, index + 1);
      else
        swprintf(number, sizeof(number) / sizeof(number[0]), L"%*d. ", digits, index + 1);

      text = number;
      text += title;
    }
    else
    {
      text = title;
    }

    SkinRect rect;
    rect.left = PLAYLIST_LIST_LEFT + (rightToLeft ? timeWidth : 0);
    rect.top = y;
    rect.right = width - PLAYLIST_LIST_RIGHT - (rightToLeft ? 0 : timeWidth);
    rect.bottom = y + fontHeight;

    /* the name of the song is shortened when it does not fit */
    ShortenText(dc, text, rect.right - rect.left);

    SkinDrawText(dc, text.c_str(), -1, &rect, rightToLeft ? TA_RIGHT : TA_LEFT);

    if (time[0])
    {
      if (rightToLeft)
      {
        rect.left = PLAYLIST_LIST_LEFT;
        rect.right = PLAYLIST_LIST_LEFT + timeWidth;
        SkinDrawText(dc, time, -1, &rect, TA_LEFT);
      }
      else
      {
        rect.left = width - PLAYLIST_LIST_RIGHT - timeWidth;
        rect.right = width - PLAYLIST_LIST_RIGHT;
        SkinDrawText(dc, time, -1, &rect, TA_RIGHT);
      }
    }
  }

  SkinSelectObjectFont(dc, oldFont);
}

/*
  The bar at the bottom of the window.  It holds the buttons of the
  playlist, the time of the songs and the buttons of the transport.
*/
void SkinPlaylistWindow::drawBottom(SkinDCHandle dc)
{
  int at = height - PLAYLIST_BOTTOM_HEIGHT;

  SkinBitBlt(dc, 0, at, 125, PLAYLIST_BOTTOM_HEIGHT, source,
             PLAYLIST_BOTTOM_LEFT, PLAYLIST_BOTTOM_TOP, SRCCOPY);

  int x = 125;
  int count = (width - 125 - 150) / 25;
  int side = 0;
  if (count >= 3)
  {
    count -= 3;
    side = 1;
  }

  while (count-- > 0)
  {
    SkinBitBlt(dc, x, at, 25, PLAYLIST_BOTTOM_HEIGHT, source,
               PLAYLIST_BOTTOM_MIDDLE, 0, SRCCOPY);
    x += 25;
  }

  count = (width - 125 - 150) % 25;
  if (count)
  {
    SkinStretchBlt(dc, x, at, count, PLAYLIST_BOTTOM_HEIGHT, source,
                   PLAYLIST_BOTTOM_MIDDLE, 0, 25, PLAYLIST_BOTTOM_HEIGHT, SRCCOPY);
    x += count;
  }

  if (side)
  {
    SkinBitBlt(dc, x, at, 75, PLAYLIST_BOTTOM_HEIGHT, source, 205, 0, SRCCOPY);
    x += 75;
  }

  SkinBitBlt(dc, x, at, 150, PLAYLIST_BOTTOM_HEIGHT, source,
             PLAYLIST_BOTTOM_RIGHT, PLAYLIST_BOTTOM_TOP, SRCCOPY);
}

/*
  The scroll bar of the list of the songs.
*/
void SkinPlaylistWindow::drawScrollBar(SkinDCHandle dc)
{
  int track = height - PLAYLIST_TITLE_HEIGHT - PLAYLIST_BOTTOM_HEIGHT;
  int thumb = 18;

  int songs = playlist ? playlist->getCount() : 0;
  int rows = visibleSongs();
  int last = songs - rows;

  int at = 0;
  if (last > 0)
  {
    if (listOffset > last)
      listOffset = last;
    at = ((track - thumb) * listOffset) / last;
    if (at < 0)
      at = 0;
  }

  int y = 0;
  for (y = 0; y < at - 28; y += 29)
    SkinBitBlt(dc, width - 15, PLAYLIST_TITLE_HEIGHT + y, 8, 29, source,
               PLAYLIST_SCROLL_TRACK, PLAYLIST_SIDE_TOP, SRCCOPY);

  int over = y + 29;
  if (thumb + at > over)
    over += 29;

  if (y < at)
    SkinBitBlt(dc, width - 15, PLAYLIST_TITLE_HEIGHT + y, 8, at - y, source,
               PLAYLIST_SCROLL_TRACK, PLAYLIST_SIDE_TOP, SRCCOPY);

  SkinBitBlt(dc, width - 15, PLAYLIST_TITLE_HEIGHT + at, 8, thumb, source,
             draggingScrollBar ? PLAYLIST_SCROLL_THUMB + 9 : PLAYLIST_SCROLL_THUMB,
             PLAYLIST_SCROLL_THUMB_Y, SRCCOPY);

  y = at + thumb;
  if (y < over && y < track)
  {
    int size = (y < track - 29) ? over - y : track - y;
    SkinBitBlt(dc, width - 15, PLAYLIST_TITLE_HEIGHT + y, 8, size, source,
               PLAYLIST_SCROLL_TRACK, PLAYLIST_SIDE_TOP + 29 - (over - y), SRCCOPY);
  }

  for (y = over; y < track; y += 29)
  {
    int size = (y < track - 29) ? 29 : track - y;
    SkinBitBlt(dc, width - 15, PLAYLIST_TITLE_HEIGHT + y, 8, size, source,
               PLAYLIST_SCROLL_TRACK, PLAYLIST_SIDE_TOP, SRCCOPY);
  }
}

/*
  The time of a part of the list, the same way the client of windows
  writes it: the hours are written when the time has them, a plus is
  added when the length of some song of the part is not known, and a
  question mark is written when no song of the part has a length.
*/
static std::wstring TimeOfTheList(int seconds, bool someUnknown)
{
  if (seconds == 0)
    return someUnknown ? L"?" : L"0:00";

  wchar_t text[32];
  if (seconds < 60 * 60)
    swprintf(text, sizeof(text) / sizeof(text[0]), L"%d:%02d", seconds / 60, seconds % 60);
  else
    swprintf(text, sizeof(text) / sizeof(text[0]), L"%d:%02d:%02d",
             seconds / 60 / 60, (seconds / 60) % 60, seconds % 60);

  std::wstring written = text;
  if (someUnknown)
    written += L'+';

  return written;
}

/*
  The times of the songs: the time of the song that plays and the time of
  the songs that are chosen.
*/
void SkinPlaylistWindow::drawTimes(SkinDCHandle dc)
{
  if (!playlist)
    return;

  /*
    The times are written with the font of the skin.
  */
  if (!renderer)
    return;

  /*
    The time of the song that plays is written with the font of the
    skin: the time that is gone in the elapsed mode and the time that is
    left in the remaining mode, the same way the client of windows
    writes it.  The client of windows writes no dash in front of the
    time that is left.
  */
  int length = 0;
  int position = 0;

  if (playback)
  {
    length = playback->getLength() / 1000;
    position = playback->getTime() / 1000;
  }

  bool timeLeft = renderer && renderer->getState()->timeLeftMode != 0;

  int shown = timeLeft ? (length - position) : position;
  if (shown < 0)
    shown = 0;

  wchar_t text[32];
  swprintf(text, sizeof(text) / sizeof(text[0]), L"%d:%02d", shown / 60, shown % 60);

  /*
    The time of the song that plays is in the box of the times, the
    same way the client of windows shows it.
  */
  renderer->drawFontTextTo(dc, text, width - 86, width - 50, height - 15);

  /*
    The time of the songs that are chosen and the time of all of them,
    the same way the client of windows writes them: a song whose length
    is not known adds a plus to the time, and a time that is made of
    such songs alone is a question mark.
  */
  int chosen = 0;
  int total = 0;
  bool chosenUnknown = false;
  bool totalUnknown = false;
  int count = playlist->getCount();

  for (int i = 0; i < count; i++)
  {
    int lengthOfSong = playlist->getLength(i);
    bool selected = playlist->isSelected(i);

    if (lengthOfSong < 0)
    {
      totalUnknown = true;
      if (selected)
        chosenUnknown = true;
      continue;
    }

    total += lengthOfSong;
    if (selected)
      chosen += lengthOfSong;
  }

  std::wstring chosenText = TimeOfTheList(chosen, chosenUnknown);
  std::wstring totalText = TimeOfTheList(total, totalUnknown);

  renderer->drawFontTextTo(dc, (chosenText + L"/" + totalText).c_str(),
                           width - 143, width - 20, height - 28);

  /*
    The number of the songs of the list is written in the free space of
    the bar, at the right of the buttons of the transport.
  */
  int songCount = playlist->getCount();

  wchar_t countText[32];
  if (songCount == 1)
    swprintf(countText, sizeof(countText) / sizeof(countText[0]), L"1 song");
  else
    swprintf(countText, sizeof(countText) / sizeof(countText[0]), L"%d songs", songCount);

  SkinFontHandle small = SkinCreateFont(-9, 0, 0, 0, 400, 0, 0, 0, 0, 0, 0, 0, 0, fontName);
  if (small)
  {
    SkinFontHandle oldSmall = SkinSelectObjectFont(dc, small);
    SkinSetTextColor(dc, colorNormal);

    SkinRect rect;
    rect.left = 180;
    rect.top = height - 30;
    rect.right = width - 56;
    rect.bottom = height - 18;
    SkinDrawText(dc, countText, -1, &rect, TA_RIGHT);

    SkinSelectObjectFont(dc, oldSmall);
    SkinDeleteObjectFont(small);
  }
}

/*
  The number of the things that a button of the bottom can do.  The
  client of windows has three of them for most of the buttons, and four
  for the one that takes the songs out of the list.
*/
int SkinPlaylistWindow::buttonOptions(int button)
{
  switch (button)
  {
    case BUTTON_ADD:
    case BUTTON_SELECT:
    case BUTTON_MISC:
    case BUTTON_LIST:   return 3;
    case BUTTON_REMOVE: return 4;
  	default:
  		break;
  }

  return 0;
}

/*
  The tip of the thing that is under the mouse of the user.  The names
  of them are the ones of the client of windows.
*/
const wchar_t *SkinPlaylistWindow::tooltipText(int x, int y)
{
  /* the buttons of the bottom of the window */
  switch (buttonAt(x, y))
  {
    case BUTTON_ADD:
      return L"Add Files to Playlist";
    case BUTTON_REMOVE:
      return L"Remove Files from Playlist";
    case BUTTON_SELECT:
      return L"Select Files in Playlist";
    case BUTTON_MISC:
      return L"Misc Actions";
    case BUTTON_LIST:
      return L"Manage Playlist";
  }

  return nullptr;
}

/*
  The cursor of the pointer of the mouse over the thing of the window.
  The bar that scrolls the list is taken up and down.
*/
int SkinPlaylistWindow::cursorSlot(int x, int y)
{
  /*
    A window that is rolled up into a bar has only the buttons of the
    bar in it.
  */
  if (shaded)
  {
    if (y >= 3 && y <= 12 && x >= width - 21 && x <= width - 2)
    {
      if (x >= width - 11)
        return SKIN_CURSOR_PLAYLIST_SHADE_CLOSE;

      return SKIN_CURSOR_PLAYLIST_SHADE_SHADE;
    }

    return SKIN_CURSOR_PLAYLIST_SHADE_DEFAULT;
  }

  /* the bar that scrolls the list */
  if (x >= width - 15 && x <= width - 7 && y >= PLAYLIST_TITLE_HEIGHT &&
      y < height - PLAYLIST_BOTTOM_HEIGHT)
  {
    return SKIN_CURSOR_PLAYLIST_SCROLL;
  }

  /* the grip at the corner makes the window another size */
  if (x >= width - 20 && y >= height - 20)
    return SKIN_CURSOR_PLAYLIST_SIZE;

  /* the button that closes the window */
  if (y >= 3 && y <= 12 && x >= width - 11 && x <= width - 2)
    return SKIN_CURSOR_PLAYLIST_CLOSE;

  /* the button that rolls the window up */
  if (y >= 3 && y <= 12 && x >= width - 30 && x < width - 11)
    return SKIN_CURSOR_PLAYLIST_SHADE;

  /* the title of the window drags it */
  if (y >= 0 && y < PLAYLIST_TITLE_HEIGHT)
    return SKIN_CURSOR_PLAYLIST_TITLE;

  return SKIN_CURSOR_PLAYLIST_DEFAULT;
}

/*
  The button of the bottom of the window that the mouse is on.  The
  places of them are the ones the client of windows uses.
*/
int SkinPlaylistWindow::buttonAt(int x, int y) const
{
  if (y < height - 30 || y >= height - 12)
    return BUTTON_NONE;

  if (x >= PLAYLIST_ADD_X && x < PLAYLIST_ADD_X + PLAYLIST_BUTTON_WIDTH)
    return BUTTON_ADD;
  if (x >= PLAYLIST_REMOVE_X && x < PLAYLIST_REMOVE_X + PLAYLIST_BUTTON_WIDTH)
    return BUTTON_REMOVE;
  if (x >= PLAYLIST_SELECT_X && x < PLAYLIST_SELECT_X + PLAYLIST_BUTTON_WIDTH)
    return BUTTON_SELECT;
  if (x >= PLAYLIST_MISC_X && x < PLAYLIST_MISC_X + PLAYLIST_BUTTON_WIDTH)
    return BUTTON_MISC;
  if (x >= width + PLAYLIST_LIST_X && x < width + PLAYLIST_LIST_X + PLAYLIST_BUTTON_WIDTH)
    return BUTTON_LIST;

  return BUTTON_NONE;
}

/*
  The thing of the stack of the button that the mouse is on.  The things
  are above the button, and the button itself is the one at the bottom of
  the stack.
*/
int SkinPlaylistWindow::optionAt(int x, int y) const
{
  if (flyoutButton == BUTTON_NONE)
    return -1;

  int at = buttonAt(x, y);
  if (at == flyoutButton)
    return 0;

  /* the place of the left of the stack of the button */
  int left;
  int pieces;
  switch (flyoutButton)
  {
    case BUTTON_ADD:    left = PLAYLIST_ADD_X;    pieces = 3; break;
    case BUTTON_REMOVE: left = PLAYLIST_REMOVE_X; pieces = 4; break;
    case BUTTON_SELECT: left = PLAYLIST_SELECT_X; pieces = 3; break;
    case BUTTON_MISC:   left = PLAYLIST_MISC_X;   pieces = 3; break;
    default:            left = width + PLAYLIST_LIST_X; pieces = 3; break;
  }

  if (x < left || x >= left + PLAYLIST_BUTTON_WIDTH)
    return -1;

  /*
    The thing at the bottom of the stack is the button itself, and the
    ones above it are the others.
  */
  int bottom = height - 30;
  for (int option = 1; option < pieces; option++)
  {
    int top = bottom - PLAYLIST_BUTTON_HEIGHT * option;
    if (y >= top && y < top + PLAYLIST_BUTTON_HEIGHT)
      return option;
  }

  return -1;
}

/*
  The little analyser of the window of the list.  It shows the sound the
  same way the analyser of the window of the player shows it, and it is
  only there when the window is wide enough for it.
*/
void SkinPlaylistWindow::drawMiniAnalyser(SkinDCHandle dc)
{
  if (!renderer)
    return;

  /* the analyser is only there when the window is wide enough */
  if (width < 350 || shaded)
    return;

  /* the place of the analyser in the window of the client of windows */
  const int left = width - 150 - 75 + 2;
  const int top = height - 26;

  renderer->drawSpectrum(dc, left, top, 72, 16, false);
}

/*
  The stack of the things that a button of the bottom can do is drawn
  above the button.  The
  thing that the mouse is on is drawn in the way that a button that is
  pressed is drawn.
*/
void SkinPlaylistWindow::drawFlyout(SkinDCHandle dc)
{
  if (flyoutButton == BUTTON_NONE)
    return;

  int left;
  int border;
  int pieces;
  int rows[4];

  switch (flyoutButton)
  {
    case BUTTON_ADD:
      left = PLAYLIST_ADD_X;
      border = PLAYLIST_FLYOUT_BORDER_ADD;
      pieces = 3;
      rows[0] = PLAYLIST_FLYOUT_ROW3;
      rows[1] = PLAYLIST_FLYOUT_ROW2;
      rows[2] = PLAYLIST_FLYOUT_ROW;
      break;

    case BUTTON_REMOVE:
      left = PLAYLIST_REMOVE_X;
      border = PLAYLIST_FLYOUT_BORDER_REMOVE;
      pieces = 4;
      rows[0] = PLAYLIST_FLYOUT_ROW4;
      rows[1] = PLAYLIST_FLYOUT_ROW;
      rows[2] = PLAYLIST_FLYOUT_ROW2;
      rows[3] = PLAYLIST_FLYOUT_ROW3;
      break;

    case BUTTON_SELECT:
      left = PLAYLIST_SELECT_X;
      border = PLAYLIST_FLYOUT_BORDER_SELECT;
      pieces = 3;
      rows[0] = PLAYLIST_FLYOUT_ROW;
      rows[1] = PLAYLIST_FLYOUT_ROW2;
      rows[2] = PLAYLIST_FLYOUT_ROW3;
      break;

    case BUTTON_MISC:
      left = PLAYLIST_MISC_X;
      border = PLAYLIST_FLYOUT_BORDER_MISC;
      pieces = 3;
      rows[0] = PLAYLIST_FLYOUT_ROW;
      rows[1] = PLAYLIST_FLYOUT_ROW2;
      rows[2] = PLAYLIST_FLYOUT_ROW3;
      break;

    default:
      left = width + PLAYLIST_LIST_X;
      border = PLAYLIST_FLYOUT_BORDER_LIST;
      pieces = 3;
      rows[0] = PLAYLIST_FLYOUT_ROW;
      rows[1] = PLAYLIST_FLYOUT_ROW2;
      rows[2] = PLAYLIST_FLYOUT_ROW3;
      break;
  }

  /* the piece of the bitmap of the thing that the button does */
  int piece;
  switch (flyoutButton)
  {
    case BUTTON_ADD:    piece = PLAYLIST_FLYOUT_ADD;    break;
    case BUTTON_REMOVE: piece = PLAYLIST_FLYOUT_REMOVE; break;
    case BUTTON_SELECT: piece = PLAYLIST_FLYOUT_SELECT; break;
    case BUTTON_MISC:   piece = PLAYLIST_FLYOUT_MISC;   break;
    default:            piece = PLAYLIST_FLYOUT_LIST;   break;
  }

  int bottom = height - 30;

  /* the border at the left of the stack */
  SkinBitBlt(dc, left - 3, bottom - PLAYLIST_BUTTON_HEIGHT * (pieces - 1),
             3, PLAYLIST_BUTTON_HEIGHT * pieces, source,
             border, PLAYLIST_FLYOUT_ROW, SRCCOPY);

  /* the things themselves, the one at the bottom of the stack is the
     button that was pressed */
  for (int option = 0; option < pieces; option++)
  {
    int y = bottom - PLAYLIST_BUTTON_HEIGHT * option;
    int pressed = (option == flyoutOption) ? 23 : 0;

    SkinBitBlt(dc, left, y, PLAYLIST_BUTTON_WIDTH, PLAYLIST_BUTTON_HEIGHT,
               source, piece + pressed, rows[option], SRCCOPY);
  }
}

/*
  The stack of the things that a button of the bottom can do is closed.
*/
void SkinPlaylistWindow::closeFlyout()
{
  if (flyoutButton == BUTTON_NONE)
    return;

  flyoutButton = BUTTON_NONE;
  flyoutOption = -1;

  refresh();
}

/*
  The thing of the stack of the button is done.
*/
void SkinPlaylistWindow::doOption(int button, int option)
{
  switch (button)
  {
    case BUTTON_ADD:
      if (option == 0)
      {
        if (onAddFiles)
          onAddFiles(addFilesContext);
      }
      else if (option == 1)
      {
        if (onAddFolder)
          onAddFolder(addFolderContext);
      }
      else
      {
        doAction(ACTION_ADD_URL);
      }
      break;

    case BUTTON_MISC:
      /* the things of this button are menus, and they open where the
         mouse is */
      if (option == 0)
        openMenu(SkinCreatePlaylistMiscOptionsMenu(), PLAYLIST_MISC_X + PLAYLIST_BUTTON_WIDTH,
                 height - 30);
      else if (option == 1)
        openMenu(SkinCreatePlaylistFileInfoMenu(), PLAYLIST_MISC_X + PLAYLIST_BUTTON_WIDTH,
                 height - 30 - PLAYLIST_BUTTON_HEIGHT);
      else
        openMenu(SkinCreatePlaylistSortMenu(), PLAYLIST_MISC_X + PLAYLIST_BUTTON_WIDTH,
                 height - 30 - PLAYLIST_BUTTON_HEIGHT * 2);
      break;

    case BUTTON_REMOVE:
      if (option == 0)
        removeSelected();
      else if (option == 1)
        cropSelected();
      else if (option == 2)
        clear();
      else
        openMenu(SkinCreatePlaylistRemoveFilesMenu(), PLAYLIST_REMOVE_X + PLAYLIST_BUTTON_WIDTH,
                 height - 30 - PLAYLIST_BUTTON_HEIGHT * 3);
      break;

    case BUTTON_SELECT:
      if (option == 0)
        selectAll();
      else if (option == 1)
        selectNone();
      else
        invertSelection();
      break;

    case BUTTON_LIST:
      if (option == 0)
        doAction(ACTION_OPEN_PLAYLIST);
      else if (option == 1)
        doAction(ACTION_SAVE_PLAYLIST);
      else
        clear();
      break;
  	default:
  		break;
  }
}

/*
  The menu of the list of the songs.  It opens with the right button of
  the mouse.
*/
void SkinPlaylistWindow::popupMenu(int x, int y)
{
  openMenu(SkinCreatePlaylistMenu(this), x, y);
}

/*
  The list of the songs is changed by the menu of it.
*/
void SkinPlaylistWindow::removeSelected()
{
  if (!playlist)
    return;

  playlist->removeSelected();
  songsChanged();
}

void SkinPlaylistWindow::selectAll()
{
  if (!playlist)
    return;

  playlist->selectAll();
  songsChanged();
}

void SkinPlaylistWindow::selectNone()
{
  if (!playlist)
    return;

  playlist->selectNone();
  songsChanged();
}

void SkinPlaylistWindow::clear()
{
  if (!playlist)
    return;

  playlist->clear();
  songsChanged();
}

void SkinPlaylistWindow::sort(int what)
{
  if (!playlist)
    return;

  playlist->sort(what, false);
  songsChanged();
}

void SkinPlaylistWindow::invertSelection()
{
  if (!playlist)
    return;

  playlist->selectInvert();
  songsChanged();
}

void SkinPlaylistWindow::cropSelected()
{
  if (!playlist)
    return;

  playlist->cropSelected();
  songsChanged();
}

void SkinPlaylistWindow::removeMissing()
{
  if (!playlist)
    return;

  playlist->removeMissing();
  songsChanged();
}

/*
  The songs that are in the list more than once are taken out of it, the
  same way the client of windows takes them out.
*/
void SkinPlaylistWindow::removeDuplicates()
{
  if (!playlist)
    return;

  playlist->removeDuplicates();
  songsChanged();
}

/*
  The songs that are chosen are moved up in the list.
*/
void SkinPlaylistWindow::moveSelectedUp()
{
  if (!playlist)
    return;

  playlist->moveSelected(-1);
  songsChanged();
}

/*
  The songs that are chosen are moved down in the list.
*/
void SkinPlaylistWindow::moveSelectedDown()
{
  if (!playlist)
    return;

  playlist->moveSelected(1);
  songsChanged();
}

/* the names of the songs of the list are made bigger */
void SkinPlaylistWindow::biggerFont()
{
  setFontHeight(fontHeight + 2);
}

/* the names of the songs of the list are made smaller */
void SkinPlaylistWindow::smallerFont()
{
  setFontHeight(fontHeight - 2);
}

/* the names of the songs of the list go back to the size they had */
void SkinPlaylistWindow::resetFont()
{
  setFontHeight(12);
}

void SkinPlaylistWindow::reverse()
{
  if (!playlist)
    return;

  playlist->reverse();
  songsChanged();
}

void SkinPlaylistWindow::shuffle()
{
  if (!playlist)
    return;

  playlist->shuffle();
  songsChanged();
}

/*
  The names of the files are bytes, one byte in every character, the
  same way the panel of the system gives them.
*/
/*
  The list of the songs is written in a file.  The kind of the file
  comes from its name: a file that ends with "pls" is written in the
  way the client of windows writes it, and any other file is written as
  a list of the names of the songs.
*/
bool SkinPlaylistWindow::saveToFile(const wchar_t *path)
{
  if (!playlist || !path || !path[0])
    return false;

  NSString *name = [NSString stringWithUTF8String:Utf8FromWide(path).c_str()];
  if (!name)
    return false;

  NSMutableString *text = [NSMutableString string];

  bool isPls = [[name.pathExtension lowercaseString] isEqualToString:@"pls"];

  if (isPls)
    [text appendString:@"[playlist]\n"];
  else
  {
    /* the file of the list of the songs says that it is one */
    [text appendString:@"#EXTM3U\n"];

    /*
      The list of the songs of the wide form of the letters says that
      it is in UTF-8 with the mark of it at the front of the file, the
      same way the client of windows writes it.
    */
    if ([[name.pathExtension lowercaseString] isEqualToString:@"m3u8"])
      [text appendString:@"﻿"];
  }

  int count = playlist->getCount();

  for (int i = 0; i < count; i++)
  {
    const wchar_t *file = playlist->getFile(i);
    if (!file)
      continue;

    const wchar_t *title = playlist->getTitle(i);
    int length = playlist->getLength(i);

    NSString *fileName = [NSString stringWithUTF8String:Utf8FromWide(file).c_str()];
    if (!fileName)
      continue;

    if (isPls)
    {
      [text appendFormat:@"File%d=%@\n", i + 1, fileName];

      if (title && title[0])
      {
        NSString *songTitle = [NSString stringWithUTF8String:Utf8FromWide(title).c_str()];
        if (songTitle)
          [text appendFormat:@"Title%d=%@\n", i + 1, songTitle];
      }

      if (length > 0)
        [text appendFormat:@"Length%d=%d\n", i + 1, length];
    }
    else
    {
      [text appendFormat:@"#EXTINF:%d,%@\n", length > 0 ? length : -1,
       title && title[0]
         ? [NSString stringWithUTF8String:Utf8FromWide(title).c_str()]
         : @""];
      [text appendFormat:@"%@\n", fileName];
    }
  }

  if (isPls)
    [text appendFormat:@"NumberOfEntries=%d\nVersion=2\n", count];

  NSError *error = nil;
  if (![text writeToFile:name atomically:YES encoding:NSUTF8StringEncoding error:&error])
    return false;

  return true;
}

/*
  The text of a file of the list of the songs is read out of it.  The
  files of the list of the songs are in UTF-8 mostly, but the ones of
  the old times are in the latin alphabet of one byte, and some of them
  are in the wide form.  The way of the letters is found out here.
*/
static NSString *textOfFile(NSString *name)
{
  NSString *text = [NSString stringWithContentsOfFile:name encoding:NSUTF8StringEncoding error:nil];
  if (text)
    return text;

  /* the mark of the way of the letters is at the front of the file */
  NSData *data = [NSData dataWithContentsOfFile:name];
  if (!data.length)
    return nil;

  const unsigned char *bytes = (const unsigned char *)data.bytes;
  if (data.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE)
    return [[NSString alloc] initWithData:data encoding:NSUTF16LittleEndianStringEncoding];
  if (data.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF)
    return [[NSString alloc] initWithData:data encoding:NSUTF16BigEndianStringEncoding];

  /* the letters of the latin alphabet of one byte are the last ones */
  return [[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding];
}

/*
  The list of the songs is read from a file.  Both the way the client of
  windows writes it and the long way of it are understood.
*/
bool SkinPlaylistWindow::loadFromFile(const wchar_t *path)
{
  if (!playlist || !path || !path[0])
    return false;

  NSString *name = [NSString stringWithUTF8String:Utf8FromWide(path).c_str()];
  if (!name)
    return false;

  NSString *text = textOfFile(name);
  if (!text)
    return false;

  /* the mark of the way of the letters is left out of the first line */
  if ([text hasPrefix:@"﻿"])
    text = [text substringFromIndex:1];

  playlist->clear();

  /* the name and the time of the song that the last line told of */
  std::wstring pendingTitle;
  int pendingLength = -1;

  NSArray<NSString *> *lines = [text componentsSeparatedByString:@"\n"];

  /* the names of the songs of the file of the client of windows */
  NSMutableDictionary<NSString *, NSString *> *files = [NSMutableDictionary dictionary];
  NSMutableDictionary<NSString *, NSString *> *titles = [NSMutableDictionary dictionary];
  NSMutableDictionary<NSString *, NSNumber *> *lengths = [NSMutableDictionary dictionary];

  for (NSString *line in lines)
  {
    NSString *trimmed = [line stringByTrimmingCharactersInSet:
                         [NSCharacterSet whitespaceCharacterSet]];
    if (!trimmed.length)
      continue;

    /* the lines of the long way of the list of the songs */
    if ([trimmed hasPrefix:@"#"])
    {
      if ([trimmed hasPrefix:@"#EXTINF:"])
      {
        NSString *rest = [trimmed substringFromIndex:8];
        NSRange comma = [rest rangeOfString:@","];
        if (comma.location == NSNotFound)
          continue;

        NSString *lengthText = [rest substringToIndex:comma.location];
        NSString *title = [rest substringFromIndex:comma.location + 1];

        pendingTitle = WideFromUtf8([title UTF8String]);
        pendingLength = [lengthText intValue];
      }
      continue;
    }

    /* the lines of the way of the client of windows */
    if ([trimmed containsString:@"="])
    {
      NSRange equals = [trimmed rangeOfString:@"="];
      NSString *key = [[trimmed substringToIndex:equals.location] lowercaseString];
      NSString *value = [trimmed substringFromIndex:equals.location + 1];

      if ([key hasPrefix:@"file"])
      {
        files[[key substringFromIndex:4]] = value;
      }
      else if ([key hasPrefix:@"title"])
      {
        titles[[key substringFromIndex:5]] = value;
      }
      else if ([key hasPrefix:@"length"])
      {
        lengths[[key substringFromIndex:6]] = @([value intValue]);
      }

      pendingTitle.clear();
      pendingLength = -1;
      continue;
    }

    /* the name of a part of the file is not a song */
    if ([trimmed hasPrefix:@"["])
      continue;

    /* a plain line is the name of a song */
    {
      std::wstring file = WideFromUtf8([trimmed UTF8String]);

      int index = playlist->getCount();
      playlist->addFile(file.c_str());

      if (!pendingTitle.empty())
        playlist->setInfo(index, pendingTitle.c_str(),
                          pendingLength > 0 ? pendingLength : -1);

      pendingTitle.clear();
      pendingLength = -1;
    }
  }

  /*
    The songs of the file of the client of windows, in their order.  The
    order of them is the number of the song.
  */
  NSArray<NSString *> *keys = [[files allKeys] sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
    NSInteger numberA = [a integerValue];
    NSInteger numberB = [b integerValue];

    if (numberA < numberB)
      return NSOrderedAscending;
    if (numberA > numberB)
      return NSOrderedDescending;

    return NSOrderedSame;
  }];

  for (NSString *key in keys)
  {
    NSString *file = files[key];

    std::wstring name = WideFromUtf8([file UTF8String]);
    int index = playlist->getCount();
    playlist->addFile(name.c_str());

    NSString *title = titles[key];
    if (title)
    {
      std::wstring songTitle = WideFromUtf8([title UTF8String]);
      NSNumber *length = lengths[key];

      playlist->setInfo(index, songTitle.c_str(), length ? [length intValue] : -1);
    }
  }

  songsChanged();
  return true;
}

/*
  The song that the mouse is on, or -1 when the mouse is not on a song.
*/
int SkinPlaylistWindow::songAt(int x, int y) const
{
  if (!playlist)
    return -1;

  if (x < PLAYLIST_LIST_LEFT || x > width - PLAYLIST_LIST_RIGHT)
    return -1;

  if (y < PLAYLIST_LIST_TOP || y >= height - PLAYLIST_BOTTOM_HEIGHT)
    return -1;

  int row = (y - PLAYLIST_LIST_TOP) / fontHeight;
  int index = listOffset + row;

  if (index < 0 || index >= playlist->getCount())
    return -1;

  return index;
}

/*
  The files that are dropped on the window of the list of the songs go
  into the list at the place of the drop.
*/
void SkinPlaylistWindow::filesDropped(const std::vector<std::wstring> &names, int x, int y)
{
  if (!playlist || !playback || names.empty())
    return;

  /*
    The row of the list that the drop is on.  The window of the client
    of windows puts the files at the end of the list when the window is
    rolled up, because then there is no list to put them in.
  */
  int at;

  if (shaded)
  {
    at = playlist->getCount();
  }
  else
  {
    int row = (y - PLAYLIST_LIST_TOP) / fontHeight;

    if (row < 0)
      at = 0;
    else if (row > visibleSongs())
      at = playlist->getCount();
    else
      at = listOffset + row;
  }

  if (at > playlist->getCount())
    at = playlist->getCount();

  std::vector<const wchar_t *> paths;
  paths.reserve(names.size());
  for (size_t i = 0; i < names.size(); i++)
    paths.push_back(names[i].c_str());

  playback->addFilesAt(at, &paths[0], (int)paths.size());
  songsChanged();
}

/*
  The action of the list is done by the object that has the window of it.
*/
void SkinPlaylistWindow::doAction(int action)
{
  if (onAction)
    onAction(actionContext, action);
}

/*
  The place of the top of a song in the list of the songs.
*/
int SkinPlaylistWindow::songTop(int index) const
{
  return PLAYLIST_LIST_TOP + (index - listOffset) * fontHeight;
}

/*
  The right button of the mouse is pressed on the list of the songs.  The
  song that is under the mouse is chosen before the menu opens, the same
  way the client of windows chooses it.
*/
void SkinPlaylistWindow::rightMouseDown(int x, int y, int flags)
{
  /*
    The right button of the mouse on the little analyser of the window
    opens the menu of the sound of the player.
  */
  if (width >= 350 && y >= height - 26 && y <= height - 8 &&
      x >= width - 225 && x <= width - 150)
  {
    openMenu(SkinCreateVisualisationMenu(nullptr), x, y);
    menuOpened = true;
    return;
  }

  /*
    The right button of the mouse on a button of the bottom opens the
    menu of the things that the button can do.
  */
  switch (buttonAt(x, y))
  {
    case BUTTON_ADD:
      openMenu(SkinCreatePlaylistAddMenu(), x, y);
      menuOpened = true;
      return;

    case BUTTON_REMOVE:
      openMenu(SkinCreatePlaylistRemoveMenu(), x, y);
      menuOpened = true;
      return;

    case BUTTON_SELECT:
      openMenu(SkinCreatePlaylistSelectMenu(), x, y);
      menuOpened = true;
      return;

    case BUTTON_MISC:
      openMenu(SkinCreatePlaylistMiscMenu(), x, y);
      menuOpened = true;
      return;

    case BUTTON_LIST:
      openMenu(SkinCreatePlaylistListMenu(), x, y);
      menuOpened = true;
      return;
  }

  selectAt(x, y, (flags & MK_CONTROL) != 0);
}

/*
  The keys of the keyboard that do their work on the list of the songs.
*/
void SkinPlaylistWindow::keyPressed(wchar_t key, int flags)
{
  bool control = (flags & MK_CONTROL) != 0;
  bool shift = (flags & MK_SHIFT) != 0;
  bool alt = (flags & MK_ALT) != 0;

  /*
    The keys of the keyboard with the alt key held down do the things
    that the menu of the list does.
  */
  if (alt && !control)
  {
    switch (key)
    {
      case L'I':
        /* the songs that are chosen are kept for later */
        doAction(ACTION_BOOKMARK);
        return;

      case L'3':
        /* the information of the song that plays is shown */
        doAction(ACTION_FILE_INFO);
        return;

      case L'S':
        /* the skins of the player are looked through */
        doAction(ACTION_SKIN_BROWSER);
        return;
    	default:
    		break;
    }
  }

  if (control && alt)
  {
    switch (key)
    {
      case L'E':
        /* the names of the songs that are chosen are read out of their
           files again */
        doAction(ACTION_REBUILD_TITLES);
        return;

      case L'G':
        /* the list of the songs is written as a page of the system */
        doAction(ACTION_GENERATE_HTML);
        return;

      case L'A':
        /* the window of the player is in front of the other windows */
        doAction(ACTION_ALWAYS_ON_TOP);
        return;
    	default:
    		break;
    }
  }

  if (control)
  {
    switch (key)
    {
      case L'A':
        /* all the songs are chosen */
        selectAll();
        return;

      case L'I':
        /* the songs that are chosen are let go, and the others are chosen */
        invertSelection();
        return;

      case L'R':
        /* the list begins again when it is over */
        if (shift)
          shuffle();
        else
          reverse();
        return;

      case L'1':
        /* the songs are put in order by the name of them */
        sort(PLAYLIST_SORT_TITLE);
        return;

      case L'2':
        /* the songs are put in order by the name of the file */
        sort(PLAYLIST_SORT_FILE);
        return;

      case L'3':
        /* the songs are put in order by the way to them */
        sort(PLAYLIST_SORT_PATH);
        return;

      case L'N':
        /* the list of the songs is emptied */
        clear();
        return;

      case L'E':
        /* the name of the song that is chosen is changed */
        doAction(ACTION_EDIT_ENTRY);
        return;

      case L'L':
        /* a place on the network is put in the list */
        doAction(ACTION_ADD_URL);
        return;

      case L'X':
        /* a place on the network opens, and it takes the place of the
           songs of the list, when the song that plays is over */
        if (playback)
          playback->setStopAfterCurrent(!playback->isStopAfterCurrent());
        return;

      case L'=':
      case L'+':
        /* the songs of the list are bigger */
        setFontHeight(fontHeight + 2);
        return;

      case L'-':
        /* the songs of the list are smaller */
        setFontHeight(fontHeight - 2);
        return;

      case L'F':
        /* the files of the songs that are chosen are shown */
        doAction(ACTION_EXPLORE_FOLDER);
        return;

      case L'O':
        /* the list of the songs is read */
        doAction(ACTION_OPEN_PLAYLIST);
        return;

      case L'S':
        /* the list of the songs is written */
        doAction(ACTION_SAVE_PLAYLIST);
        return;
    	default:
    		break;
    }

    return;
  }

  switch (key)
  {
    case L'L':
      /* the files are put in the list */
      if (shift)
      {
        if (onAddFolder)
          onAddFolder(addFolderContext);
      }
      else
      {
        if (onAddFiles)
          onAddFiles(addFilesContext);
      }
      return;

    case L'I':
      /* the songs that are chosen are let go, and the others are chosen */
      invertSelection();
      return;

    case L'Z':
      /* the song before */
      if (playback) playback->previous();
      return;

    case L'X':
      /* the song plays */
      if (playback) playback->play();
      return;

    case L'C':
      /* the song pauses */
      if (playback) playback->pause();
      return;

    case L'V':
      /* the song stops */
      if (playback) playback->stop();
      return;

    case L'B':
      /* the song after */
      if (playback) playback->next();
      return;

    case L'J':
      /* the song of the file goes on */
      doAction(ACTION_JUMP_TO_FILE);
      return;
  	default:
  		break;
  }

  /* the delete key takes the songs that are chosen out of the list */
  if (alt && (key == 0x7F || key == 0x08))
  {
    removeMissing();
    return;
  }
}

/*
  The keys of the keyboard that have no letter of them.  The delete key
  takes the songs that are chosen out of the list.
*/
void SkinPlaylistWindow::keyDown(int key, int flags)
{
  switch (key)
  {
    case VK_SPACE:
    {
      /*
        The song that plays is shown in the list.
      */
      if (!playlist)
        return;

      int current = playlist->getCurrent();
      if (current < 0)
        return;

      /* the list is put so that the song that plays is in it */
      int rows = visibleSongs();
      if (rows > 0)
      {
        int row = current - listOffset;
        if (row < 0)
          setOffset(current);
        else if (row >= rows)
          setOffset(current - rows + 1);
      }

      scrollTo(PLAYLIST_LIST_TOP + (current - listOffset) * fontHeight);
      return;
    }

    case VK_RETURN:
    {
      /* the song that is chosen plays, with the alt key */
      if (flags & MK_ALT)
      {
        moveSelectedUp();
        return;
      }

      scrollTo(listOffset * fontHeight - fontHeight);
      return;
    }

    case VK_DOWN:
      /* the songs that are chosen go down in the list with the alt key */
      if (flags & MK_ALT)
      {
        moveSelectedDown();
        return;
      }

      scrollTo((listOffset + 1) * fontHeight);
      return;

    case VK_PRIOR:
      scrollTo(listOffset * fontHeight - fontHeight * visibleSongs());
      return;

    case VK_NEXT:
      scrollTo((listOffset + 1) * fontHeight);
      return;

    case VK_LEFT:
      if (playback) playback->seekRelative(-5);
      return;

    case VK_RIGHT:
      if (playback) playback->seekRelative(5);
      return;

    case VK_NUMPAD1:
      if (playback) playback->jumpBack(10);
      return;

    case VK_NUMPAD3:
      if (playback) playback->jumpForward(10);
      return;

    case VK_NUMPAD7:
      if (playback) playback->seekRelative(-5);
      return;

    case VK_NUMPAD9:
      if (playback) playback->seekRelative(5);
      return;

    case VK_INSERT:
      /* the folder of the songs is put in the list */
      if (onAddFolder)
        onAddFolder(addFolderContext);
      return;

    case VK_F3:
      /* the list of the songs is looked through */
      doAction(ACTION_SEARCH);
      return;

    case VK_F5:
      /* the skin of the player is read again */
      doAction(ACTION_REFRESH_SKIN);
      return;

    case VK_F4:
      /* the window of the list of the songs is closed */
      if ((flags & MK_CONTROL) && onClose)
        onClose(closeContext);
      return;

    case VK_NUMPAD0:
      /* the files are put in the list */
      if (onAddFiles)
        onAddFiles(addFilesContext);
      return;

    case VK_NUMPAD2:
    case VK_NUMPAD8:
    {
      /* the sound of the player is louder or quieter */
      if (!playback)
        return;

      int volume = playback->getVolume();
      volume += (key == VK_NUMPAD8) ? 4 : -4;

      if (volume > 255) volume = 255;
      if (volume < 0) volume = 0;

      playback->setVolume(volume);
      return;
    }

    case VK_NUMPAD4:
      if (playback) playback->previous();
      return;

    case VK_NUMPAD5:
      if (playback) playback->play();
      return;

    case VK_NUMPAD6:
      if (playback) playback->next();
      return;

    case VK_DECIMAL:
      /* the song of the file goes on */
      doAction(ACTION_JUMP_TO_FILE);
      return;
  	default:
  		break;
  }

  if (key != VK_DELETE && key != 0x75)
    return;

  if (flags & MK_ALT)
  {
    /* the songs that are not there are taken out of the list */
    removeMissing();
    return;
  }

  if (flags & MK_CONTROL)
  {
    /* the songs that are not there are taken out of the list when the
       shift key is held down as well */
    if (flags & MK_SHIFT)
    {
      removeMissing();
      return;
    }

    /* the songs that are chosen are taken out of the list, and the rest
       stays */
    cropSelected();
    return;
  }

  /* the songs that are chosen are taken out of the list */
  removeSelected();
}

/*
  The song that the mouse is on is chosen when the right button of the
  mouse is pressed on it.  When the control key is
  held down, the song that is on is let go instead.
*/
void SkinPlaylistWindow::selectAt(int x, int y, bool withControl)
{
  if (!playlist)
    return;

  int index = songAt(x, y);
  if (index < 0)
    return;

  if (!withControl)
  {
    /* the songs that were chosen are let go */
    playlist->selectNone();
    playlist->select(index, false);
  }
  else
  {
    /* the song that is on is chosen or let go */
    playlist->select(index, true);
  }

  songsChanged();
}

/*
  The place of the list that the window shows.  The scroll bar of the
  list is dragged to it.
*/
void SkinPlaylistWindow::scrollTo(int y)
{
  if (!playlist)
    return;

  int track = height - PLAYLIST_TITLE_HEIGHT - PLAYLIST_BOTTOM_HEIGHT - 18;
  if (track < 1)
    track = 1;

  int last = playlist->getCount() - visibleSongs();
  if (last < 0)
    last = 0;

  int at = ((y - PLAYLIST_TITLE_HEIGHT) * last) / track;
  if (at < 0)
    at = 0;
  if (at > last)
    at = last;

  listOffset = at;
}

/*
  The list of the songs is put at a place of it.
*/
void SkinPlaylistWindow::setOffset(int offset)
{
  if (!playlist)
    return;

  int last = playlist->getCount() - visibleSongs();
  if (last < 0)
    last = 0;

  if (offset > last)
    offset = last;
  if (offset < 0)
    offset = 0;

  listOffset = offset;
}

/*
  The song whose name has the text of it in it is looked for, the same
  way the client of windows looks for it.  The place of the song in the
  list comes back, or -1 when there is no such song.
*/
int SkinPlaylistWindow::findSong(const wchar_t *text)
{
  if (!playlist || !text || !text[0])
    return -1;

  for (int i = 0; i < playlist->getCount(); i++)
  {
    const wchar_t *title = playlist->getTitle(i);
    if (!title || !title[0])
      continue;

    if (wcsstr(title, text))
      return i;
  }

  return -1;
}

/*
  A song is brought into the sight of the list of the songs and it is
  chosen, so that it is the one that is in the middle.
*/
void SkinPlaylistWindow::showSong(int index)
{
  if (!playlist)
    return;

  if (index < 0 || index >= playlist->getCount())
    return;

  scrollToSong(index);

  /* the song is chosen, so that it is the one that is in the middle */
  playlist->select(index, false);
  songsChanged();
}

/*
  The song that plays is shown in the list of the songs.
*/
void SkinPlaylistWindow::showPlayingSong()
{
  if (!playlist)
    return;

  showSong(playlist->getCurrent());
}

/*
  A song is brought into the sight of the list of the songs, when a song
  begins to play.  The songs that are chosen are not changed by it.

  The client of windows brings a song that is not in sight to the middle
  of the list, and leaves the list alone when the song is in sight
  already.  The rows of the window that is not rolled up are the ones
  that count, so that the song is in sight when the window comes back
  from its bar.
*/
void SkinPlaylistWindow::scrollToSong(int index)
{
  if (!playlist)
    return;

  int count = playlist->getCount();
  if (index < 0 || index >= count)
    return;

  int rows = rowsOfTheWindow();
  if (rows < 1)
    rows = 1;

  /* the song is in sight already */
  if (index >= listOffset && index < listOffset + rows)
    return;

  int offset = index - rows / 2;
  if (offset < 0)
    offset = 0;

  /* the end of the list is not scrolled past */
  if (offset + rows > count)
    offset = count - rows;

  /* the whole list is in the window */
  if (rows >= count || offset < 0)
    offset = 0;

  if (offset == listOffset)
    return;

  listOffset = offset;
  refresh();
}

/*
  The number of the songs that the window shows when it is not rolled up.
*/
int SkinPlaylistWindow::rowsOfTheWindow() const
{
  int heightOfTheList = shaded ? unrolledHeight : height;

  int rows = (heightOfTheList - PLAYLIST_BOTTOM_HEIGHT - PLAYLIST_TITLE_HEIGHT - 2) / fontHeight;
  if (rows < 1)
    rows = 1;

  return rows;
}

/*
  The wheel of the mouse moves through the list of the songs.
*/
void SkinPlaylistWindow::wheelEvent(int delta)
{
  if (!playlist)
    return;

  int last = playlist->getCount() - visibleSongs();
  if (last <= 0)
    return;

  /*
    The wheel of the mouse scrolls the list of the songs, when
    the switch of it is on.
  */
  int lines = 1;
  const SkinState *state = renderer ? renderer->getState() : nullptr;
  if (state)
  {
    lines = state->playlistScrollSize;
    if (lines < 1)
      lines = 1;
    if (state->playlistWheelDouble)
      lines *= 2;
  }

  listOffset += (delta > 0 ? -1 : 1) * lines;
  if (listOffset < 0)
    listOffset = 0;
  if (listOffset > last)
    listOffset = last;
}

/*
  The mouse of the playlist.  The type of the event is 1 for a press, 0
  for a move and -1 for a release.
*/
/*
  A double click on the title of the window rolls it up into a bar, and a
  double click on a song of the list plays it.
*/
void SkinPlaylistWindow::doubleClick(int x, int y, int flags)
{
  (void)flags;

  if (y <= 14 && x < width - 20)
  {
    toggleShade();
    return;
  }

  /*
    The buttons of the bottom of the window have a thing of their own
    when they are chosen twice.
  */
  if (y >= height - 30 && y <= height - 12)
  {
    int button = buttonAt(x, y);

    switch (button)
    {
      case BUTTON_ADD:
        if (onAddFiles)
          onAddFiles(addFilesContext);
        break;
      case BUTTON_REMOVE:
        removeSelected();
        break;
      case BUTTON_SELECT:
        selectAll();
        break;
      case BUTTON_MISC:
        flyoutButton = button;
        flyoutOption = 0;
        refresh();
        break;
      case BUTTON_LIST:
        doAction(ACTION_OPEN_PLAYLIST);
        break;
    	default:
    		break;
    }

    return;
  }

  if (!playlist || !playback)
    return;

  /* the song that is under the mouse plays */
  int index = songAt(x, y);
  if (index >= 0)
    playback->playFile(index);
}

void SkinPlaylistWindow::mouseEvent(int x, int y, int type, int flags)
{
  /*
    A window that is rolled up into a bar has only the buttons of the
    bar: the one that makes it the size it was and the one that closes
    it.
  */
  if (shaded)
  {
    if (y >= 3 && y <= 12 && x >= width - 21 && x <= width - 2)
    {
      if (type == 1)
        pressedClose = (x >= width - 11);
      else if (type == -1 && pressedClose)
      {
        pressedClose = false;
        if (x >= width - 11 && onClose)
          onClose(closeContext);
        else if (x < width - 11)
          toggleShade();
      }
    }
    else
      pressedClose = false;

    return;
  }

  /* the buttons of the title bar */
  if (y >= 3 && y <= 12 && x >= width - 30 && x <= width - 2)
  {
    if (type == 1)
    {
      pressedClose = (x >= width - 11);
      pressedShade = (x < width - 11);
    }
    else if (type == -1 && (pressedClose || pressedShade))
    {
      pressedClose = false;
      pressedShade = false;

      if (x >= width - 11)
      {
        if (onClose)
          onClose(closeContext);
      }
      else if (x < width - 11)
        toggleShade();
    }
    return;
  }
  pressedClose = false;
  pressedShade = false;

  /* the button that opens the options of the list */
  if (x >= width - 44 && x < width - 22 && y >= height - 31 && y < height - 15)
  {
    if (type == 1)
      openMenu(SkinCreatePlaylistListMenu(), x, y);
    return;
  }

  /*
    The grip at the corner makes the window another size.  The window
    grows while the mouse is held down, even when the mouse comes out of
    the corner, for the corner goes away when the window grows.
  */
  if (type == 1 && x >= width - 20 && y >= height - 20)
  {
    resizing = true;
    resizeX = x;
    resizeY = y;
    resizeWidth = width;
    resizeHeight = height;
    return;
  }

  if (resizing)
  {
    if (type == 0)
    {
      int wantedHeight = resizeHeight + (y - resizeY);
      int wantedWidth = resizeWidth + (x - resizeX);

      if (freeSize)
      {
        /*
          The window is made another size freely, when the option of it is on.
        */
        if (wantedWidth < PLAYLIST_WINDOW_WIDTH)
          wantedWidth = PLAYLIST_WINDOW_WIDTH;
        if (wantedHeight < PLAYLIST_WINDOW_HEIGHT)
          wantedHeight = PLAYLIST_WINDOW_HEIGHT;

        setSize(wantedWidth, wantedHeight);
      }
      else
      {
        /*
          The window grows in steps: 29 pixels for every song of the
          list and 25 pixels for every piece of the skin.
        */
        int steps = (wantedHeight - PLAYLIST_WINDOW_HEIGHT) / 29;
        if (steps < 0)
          steps = 0;

        int stepsWidth = (wantedWidth - PLAYLIST_WINDOW_WIDTH) / 25;
        if (stepsWidth < 0)
          stepsWidth = 0;

        setSize(PLAYLIST_WINDOW_WIDTH + stepsWidth * 25,
                PLAYLIST_WINDOW_HEIGHT + steps * 29);
      }
    }
    else if (type == -1)
      resizing = false;

    return;
  }

  /* the scroll bar of the list */
  if (x >= width - 15 && x <= width - 7 &&
      y >= PLAYLIST_TITLE_HEIGHT && y <= height - PLAYLIST_BOTTOM_HEIGHT)
  {
    if (type == 1)
    {
      draggingScrollBar = true;
      scrollTo(y);
    }
    else if (type == -1)
      draggingScrollBar = false;
    return;
  }

  if (draggingScrollBar)
  {
    if (type == 0)
      scrollTo(y);
    else if (type == -1)
      draggingScrollBar = false;
    return;
  }

  /*
    The buttons of the transport, at the right of the bar at the bottom.
    They are in the places the client of windows has them: the one of the
    song before, the one of the play, the one of the pause, the one of the
    stop, the one of the song after and the one of the files.  The place
    of them is at the right of the window, so they move with it when the
    window is made another size.
  */
  if (y >= height - 15 && y <= height - 8 && x >= width - 144 && x < width - 91)
  {
    if (type == 1)
    {
      int at = width - 144;

      /* the buttons are not all of the same size, the way the client of windows has them */
      int button = 5 - (x < at + 45) - (x < at + 36) - (x < at + 27) -
                   (x < at + 17) - (x < at + 7);

      bool shift = (flags & MK_SHIFT) != 0;
      bool control = (flags & MK_CONTROL) != 0;

      /*
        The buttons of the transport work with the shift and the control
        keys, and the others rewind, go to the start or the end of the
        list, stop with a fade out or stop after the song that plays.
      */
      if (button == PLAYLIST_BUTTON_EJECT)
      {
        if (control && onAddURL)
          onAddURL(addURLContext);
        else if (shift && onAddFolder)
          onAddFolder(addFolderContext);
        else if (onAddFiles)
          onAddFiles(addFilesContext);
      }
      else if (playback)
      {
        switch (button)
        {
          case PLAYLIST_BUTTON_PREVIOUS:
            if (shift)
              playback->seekRelative(-5);
            else if (control)
              playback->first();
            else
              playback->previous();
            break;
          case PLAYLIST_BUTTON_PLAY:
            if (shift && onAddFiles)
              onAddFiles(addFilesContext);
            else if (control && onAddURL)
              onAddURL(addURLContext);
            else
              playback->play();
            break;
          case PLAYLIST_BUTTON_PAUSE:
            playback->pause();
            break;
          case PLAYLIST_BUTTON_STOP:
            if (shift)
              playback->fadeOutAndStop();
            else if (control)
              playback->setStopAfterCurrent(!playback->isStopAfterCurrent());
            else
              playback->stop();
            break;
          case PLAYLIST_BUTTON_NEXT:
            if (shift)
              playback->seekRelative(5);
            else if (control)
              playback->last();
            else
              playback->next();
            break;
        	default:
        		break;
        }
      }
    }
    return;
  }

  /*
    The stack of the things that a button of the bottom can do is open.
    The thing that the mouse is on is the one that is done when the
    mouse is pressed, and the stack is closed.
  */
  if (flyoutButton != BUTTON_NONE)
  {
    if (oldSchoolButtons)
    {
      if (type == 1)
      {
        /* the thing is done when the mouse comes up */
      }
      else if (type == 0)
      {
        int option = optionAt(x, y);
        if (option != flyoutOption)
        {
          flyoutOption = option;
          refresh();
        }
      }
      else if (type == -1)
      {
        int option = optionAt(x, y);
        int button = flyoutButton;

        closeFlyout();

        if (option >= 0)
          doOption(button, option);
      }
    }
    else
    {
      if (type == 1)
      {
        int option = optionAt(x, y);
        int button = flyoutButton;

        closeFlyout();

        if (option >= 0)
          doOption(button, option);
      }
      else if (type == 0)
      {
        int option = optionAt(x, y);
        if (option != flyoutOption)
        {
          flyoutOption = option;
          refresh();
        }
      }
    }

    return;
  }

  /* the buttons at the bottom of the window */
  if (y >= height - 30 && y <= height - 12)
  {
    if (type == 1)
    {
      /*
        The button opens the stack of the things that it can do, the
        same way the client of windows opens it.
      */
      int button = buttonAt(x, y);
      if (button != BUTTON_NONE)
      {
        flyoutButton = button;
        flyoutOption = 0;
        refresh();
      }
    }
    return;
  }

  /* the songs of the list */
  int index = songAt(x, y);

  /*
    The time of the song that plays is written in the bar of the bottom
    of the window, and a click on it changes it between the time that is
    gone and the time that is left.
  */
  if (type == 1 && y >= height - 24 && y <= height - 6 &&
      x >= width - 95 && x <= width - 48)
  {
    if (onAction)
      onAction(actionContext, ACTION_TIME_DISPLAY);

    return;
  }

  if (index < 0)
  {
    if (type == -1)
    {
      draggingSong = false;
      shiftSelection = false;
    }
    return;
  }

  /*
    The songs that are taken with the mouse go to the place of the list
    that the mouse is over, when the mouse is on the edge of it.
  */
  if (draggingSong)
  {
    if (type == 0)
    {
      int m = songAt(x, y - draggingOffset);

      if (y < 10)
      {
        /* the list goes up when the mouse is at its top edge */
        listOffset--;
        if (listOffset < 0)
        {
          listOffset = 0;
          draggingTo = 0;
        }

        m = songAt(x, y - draggingOffset);
        refresh();
      }
      else if (y > height - 28)
      {
        /* the list goes down when the mouse is at its bottom edge */
        int rows = visibleSongs();
        int last = playlist->getCount() - rows;
        if (last < 0) last = 0;

        listOffset++;
        if (listOffset > last)
        {
          listOffset = last;
          draggingTo = playlist->getCount();
        }

        m = songAt(x, y - draggingOffset);
        refresh();
      }

      if (m >= 0 && m != draggingTo)
      {
        int v = playlist->getCount();

        /* the songs go down */
        while (m > draggingTo)
        {
          if (!playlist->isSelected(v - 1))
          {
            for (int which = v - 2; which >= 0; which--)
            {
              if (!playlist->isSelected(which))
                continue;

              if (anchorIndex == which)
                anchorIndex = which + 1;

              playlist->swap(which, which + 1);
            }
          }

          draggingTo++;
        }

        /* the songs go up */
        while (m < draggingTo)
        {
          if (!playlist->isSelected(0))
          {
            for (int which = 1; which < v; which++)
            {
              if (!playlist->isSelected(which))
                continue;

              if (anchorIndex == which)
                anchorIndex = which - 1;

              playlist->swap(which, which - 1);
            }
          }

          draggingTo--;
        }

        songsChanged();
      }
    }
    else if (type == -1)
    {
      /*
        The song that is at the place of the drop is chosen when the
        mouse comes up, unless the shift key was held down, the same
        way the client of windows chooses it.
      */
      if (!shiftSelection)
      {
        int wh = songAt(x, y);

        if (wh >= 0 && !(flags & MK_CONTROL) && playlist->isSelected(wh))
        {
          playlist->selectNone();
          playlist->select(wh, false);
          songsChanged();
        }
      }

      draggingSong = false;
      shiftSelection = false;
    }

    return;
  }

  if (type == 1)
  {
    bool twice = (x == lastClickX && y == lastClickY &&
                  lastClickTime && nowMilliseconds() - lastClickTime < 500);

    lastClickX = x;
    lastClickY = y;
    lastClickTime = nowMilliseconds();

    if (!playlist)
      return;

    if (twice)
    {
      /* the song is played when it is chosen twice */
      if (playback)
        playback->playFile(index);
    }
    else
    {
      bool control = (flags & MK_CONTROL) != 0;
      bool shift = (flags & MK_SHIFT) != 0;

      if (!control && !playlist->isSelected(index))
        playlist->selectNone();

      if (shift && anchorIndex >= 0)
      {
        /*
          The selection is made from the song that was chosen first to
          the song that the mouse is on, with the shift key.
        */
        if (!control && playlist->isSelected(index))
          playlist->selectNone();

        int from = anchorIndex < index ? anchorIndex : index;
        int to = anchorIndex < index ? index : anchorIndex;

        for (int which = from; which <= to; which++)
          playlist->setSelected(which, true);

        shiftSelection = true;
      }
      else
      {
        /* the control key lets the song go, and the plain press lets
           it go or makes it chosen, with the mouse, so that it can be put in
         another place of the list */
        if (control)
          playlist->select(index, true);
        else
          playlist->select(index, false);
        anchorIndex = index;
        draggingSong = true;
        draggingIndex = index;
        draggingTo = index;
        draggingOffset = y - songTop(index);
      }
    }
  }
}

/*
  The songs of the list are taken out of the disk.  The songs that are chosen are the
  ones that are taken out.
*/
void SkinPlaylistWindow::removeFilesFromDisk()
{
  if (!playlist)
    return;

  for (int i = 0; i < playlist->getCount(); i++)
  {
    if (!playlist->isSelected(i))
      continue;

    const wchar_t *file = playlist->getFile(i);
    if (!file || !file[0])
      continue;

    NSString *path = [NSString stringWithUTF8String:Utf8FromWide(file).c_str()];
    if (!path)
      continue;

    NSURL *url = [NSURL fileURLWithPath:path];

    if (playback && playback->isRecycleBin())
    {
      /*
        The song goes to the bin of the trash of the system.
      */
      [[NSFileManager defaultManager] trashItemAtURL:url resultingItemURL:nil error:nil];
    }
    else
    {
      [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
    }
  }

  /* the songs that are taken out are not in the list any more */
  removeSelected();
}

/*
  The names of the songs of the list are read out of their files again.
*/
void SkinPlaylistWindow::rebuildTitles()
{
  if (!playlist)
    return;

  for (int i = 0; i < playlist->getCount(); i++)
  {
    if (!playlist->isSelected(i))
      continue;

    const wchar_t *file = playlist->getFile(i);
    if (!file || !file[0])
      continue;

    /*
      The name of the song comes out of the tags of the file, in the way
      that it is wanted.
    */
    std::string name = playback ? playback->titleOfFile(file) : std::string();

    playlist->setInfo(i, WideFromUtf8(name).c_str(), playlist->getLength(i));

    setNamesOfSong(i, file);
  }

  songsChanged();
}

/*
  The names of a song are kept in the list, for the list can be put in
  order by them.
*/
void SkinPlaylistWindow::setNamesOfSong(int index, const wchar_t *file)
{
  if (!playlist || !file || !file[0])
    return;

  SongTag tag;
  if (!TagRead(file, &tag))
    return;

  std::wstring artist = WideFromUtf8(tag.artist);
  std::wstring album = WideFromUtf8(tag.album);

  playlist->setNames(index, artist.c_str(), album.c_str(), tag.rating);
}

/*
  The names of all the songs of the list are read out of their files
  again.
*/
void SkinPlaylistWindow::rebuildAllTitles()
{
  if (!playlist)
    return;

  for (int i = 0; i < playlist->getCount(); i++)
  {
    const wchar_t *file = playlist->getFile(i);
    if (!file || !file[0])
      continue;

    std::string name = playback ? playback->titleOfFile(file) : std::string();

    playlist->setInfo(i, WideFromUtf8(name).c_str(), playlist->getLength(i));

    setNamesOfSong(i, file);
  }

  songsChanged();
}

/*
  The rate that is given to the songs of the list is written into their
  files.
*/
void SkinPlaylistWindow::rateSelected(int rating)
{
  if (!playlist)
    return;

  for (int i = 0; i < playlist->getCount(); i++)
  {
    if (!playlist->isSelected(i))
      continue;

    const wchar_t *file = playlist->getFile(i);
    if (!file || !file[0])
      continue;

    TagWriteRating(file, rating);
  }
}

/*
  The list of the songs is written as a page of the system.
*/
bool SkinPlaylistWindow::saveAsHtml(const wchar_t *path)
{
  if (!playlist || !path || !path[0])
    return false;

  NSString *name = [NSString stringWithUTF8String:Utf8FromWide(path).c_str()];
  if (!name)
    return false;

  NSMutableString *text = [[NSMutableString alloc] init];

  [text appendString:@"<html>\n<head>\n<title>Winamp Playlist</title>\n</head>\n<body>\n"];
  [text appendString:@"<table border=\"1\">\n"];
  [text appendString:@"<tr><th>#</th><th>Title</th><th>Length</th><th>File</th></tr>\n"];

  for (int i = 0; i < playlist->getCount(); i++)
  {
    const wchar_t *title = playlist->getTitle(i);
    const wchar_t *file = playlist->getFile(i);
    int length = playlist->getLength(i);

    NSString *nameOfSong = title && title[0]
      ? [NSString stringWithUTF8String:Utf8FromWide(title).c_str()]
      : @"";

    NSString *place = file && file[0]
      ? [NSString stringWithUTF8String:Utf8FromWide(file).c_str()]
      : @"";

    [text appendFormat:@"<tr><td>%d</td><td>%@</td><td>%@</td><td>%@</td></tr>\n",
     i + 1, nameOfSong,
     length > 0 ? [NSString stringWithFormat:@"%d:%02d", length / 60, length % 60] : @"-",
     place];
  }

  [text appendString:@"</table>\n</body>\n</html>\n"];

  NSError *error = nil;
  return [text writeToFile:name atomically:YES encoding:NSUTF8StringEncoding error:&error];
}

/*
  The file of a song of the list is changed, and the name of the song
  comes out of the new file, when the name of a song of the list is changed.
*/
void SkinPlaylistWindow::setEntryFile(int index, const wchar_t *file, const wchar_t *title,
                                      int length)
{
  if (!playlist || !file)
    return;

  if (index < 0 || index >= playlist->getCount())
    return;

  playlist->setFile(index, file, title, length);

  songsChanged();
}
