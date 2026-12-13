/*
  The window of the equalizer of the player.

  The window is drawn out of the bitmap of the skin.
*/

#include "skin_equalizer_window.h"

#include <iomanip>
#include <math.h>
#include <sstream>
#include <string.h>

/*
  AppKit drags in the Carbon scheduler header, which typedefs ThreadID.
  The api layer has a class of the same name, so the Carbon one is
  renamed while the AppKit headers are read.
*/
#define ThreadID CarbonThreadID
#import <AppKit/AppKit.h>
#undef ThreadID

#include "skin_cursor.h"
#include "skin_files.h"
#include "skin_menu.h"

/* the buttons that are held down */

/* the place of the sliders of the equalizer */
#define EQUALIZER_SLIDER_TOP    38
#define EQUALIZER_SLIDER_HEIGHT 63
#define EQUALIZER_SLIDER_WIDTH  14

/* the places of the switches of the equalizer */
#define EQUALIZER_SWITCH_TOP    18
#define EQUALIZER_ON_WIDTH      25
#define EQUALIZER_AUTO_WIDTH    33

/* the place of the graph of the equalizer */
#define EQUALIZER_GRAPH_LEFT    86
#define EQUALIZER_GRAPH_TOP     17
#define EQUALIZER_GRAPH_WIDTH   113
#define EQUALIZER_GRAPH_HEIGHT  19

/*
  The places of the pieces of the bitmap of the equalizer.
*/
#define EQUALIZER_TITLE_ACTIVE    134
#define EQUALIZER_TITLE_INACTIVE  149
#define EQUALIZER_CLOSE_BUTTON    116
#define EQUALIZER_SHADE_BUTTON    137
#define EQUALIZER_SWITCHES        119
#define EQUALIZER_PRESETS         164
#define EQUALIZER_PRESETS_PRESSED 176
#define EQUALIZER_GROOVES         164
#define EQUALIZER_GROOVES_TWO     229
#define EQUALIZER_THUMB           164
#define EQUALIZER_GRAPH           294
#define EQUALIZER_PREAMP_LINE     314
#define EQUALIZER_CURVE           115

SkinEqualizerWindow::SkinEqualizerWindow()
  : eqBitmap(0),
    eqExBitmap(0),
    source(0),
    equalizer(nullptr),
    playback(nullptr),
    volume(255),
    balance(0),
    presets(nullptr),
    pressedSlider(-1),
    pressedSwitch(0),
    pressedPresets(false),
    isoFrequencies(false),
    pressedQuick(false),
    onEqValue(nullptr),
    eqValueContext(nullptr),
    pressedClose(false),
    shaded(false),
    clickOffset(5),
    onClose(nullptr),
    closeContext(nullptr),
    mainWindow(nullptr),
    pressedControl(0)
{
  source = SkinCreateCompatibleDC(0);
}

SkinEqualizerWindow::~SkinEqualizerWindow()
{
  unload();
}

/*
  The bitmap of the equalizer is let go, for the skin of the player has
  been changed.
*/
void SkinEqualizerWindow::unload()
{
  if (eqBitmap)
  {
    SkinDeleteObject(eqBitmap);
    eqBitmap = 0;
  }

  if (eqExBitmap)
  {
    SkinDeleteObject(eqExBitmap);
    eqExBitmap = 0;
  }
}

/*
  The bitmap of the equalizer is read out of the skin again, for the
  skin of the player has been changed.
*/
bool SkinEqualizerWindow::reload(const wchar_t *directory, const wchar_t *builtinDirectory)
{
  unload();

  return load(directory, builtinDirectory);
}

bool SkinEqualizerWindow::load(const wchar_t *directory, const wchar_t *builtinDirectory)
{
  if (eqBitmap)
    return true;

  /*
    The bands of the equalizer are the ones of the client of windows or
    the ones of the standard.  The picture of the window is another one
    when the bands are the ones of the standard.
  */
  bool standard = isoFrequencies;

  if (standard)
  {
    eqBitmap = LoadSkinBitmap(directory, builtinDirectory, "eqmain_iso.bmp");
    if (!eqBitmap)
      eqBitmap = LoadSkinBitmap(directory, builtinDirectory, "EQMAIN_ISO.BMP");
  }

  if (!eqBitmap)
  {
    eqBitmap = LoadSkinBitmap(directory, builtinDirectory, "eqmain.bmp");
    if (!eqBitmap)
      eqBitmap = LoadSkinBitmap(directory, builtinDirectory, "EQMAIN.BMP");
  }

  if (!eqBitmap)
    return false;

  /* the bitmap of the bar of a window that is rolled up */
  eqExBitmap = LoadSkinBitmap(directory, builtinDirectory, "eq_ex.bmp");
  if (!eqExBitmap)
    eqExBitmap = LoadSkinBitmap(directory, builtinDirectory, "EQ_EX.BMP");

  SkinSelectObject(source, eqBitmap);
  return true;
}

/*
  The place of a slider of the equalizer.  The first one is the volume in
  front of the bands, the ones that come after it are the bands.
*/
/*
  The tip of the thing that is under the mouse of the user.  The names
  of them are the ones of the client of windows: the name of the volume
  in front of the bands, the frequency of every band of the sound and
  the names of the switches of the window.
*/
const wchar_t *SkinEqualizerWindow::tooltipText(int x, int y)
{
  /* the frequencies of the bands of the sound */
  static const wchar_t *const frequencies[EQUALIZER_BANDS] = {
    L"70 Hz", L"180 Hz", L"320 Hz", L"600 Hz",
    L"1 KHz", L"3 KHz", L"6 KHz", L"12 KHz", L"14 KHz", L"16 KHz"
  };

  /* the frequencies of the bands of the sound when they are the ones of
     the standard */
  static const wchar_t *const standard[EQUALIZER_BANDS] = {
    L"31.5 Hz", L"63 Hz", L"125 Hz", L"250 Hz",
    L"500 Hz", L"1 KHz", L"2 KHz", L"4 KHz", L"8 KHz", L"16 KHz"
  };

  bool iso = isoFrequencies;

  /* the volume in front of the bands and the bands themselves */
  for (int which = 0; which <= EQUALIZER_BANDS; which++)
  {
    int at = sliderPosition(which);

    if (x >= at && x <= at + 12 && y >= 39 && y <= 98)
    {
      if (!which)
        return L"Preamp";

      return iso ? standard[which - 1] : frequencies[which - 1];
    }
  }

  /* the switch of the equalizer and the one of the automatic loading */
  if (x >= 14 && x <= 14 + EQUALIZER_ON_WIDTH + EQUALIZER_AUTO_WIDTH &&
      y >= EQUALIZER_SWITCH_TOP && y <= EQUALIZER_SWITCH_TOP + 12)
  {
    if (x >= 14 + EQUALIZER_ON_WIDTH)
      return L"EQ auto";

    return L"EQ on/off";
  }

  /* the button of the presets */
  if (x >= 217 && x <= 217 + 44 && y >= EQUALIZER_SWITCH_TOP && y <= EQUALIZER_SWITCH_TOP + 12)
    return L"Open presets";

  return nullptr;
}

/*
  The cursor of the pointer of the mouse over the thing of the window.
  The sliders of the sound are taken up and down.
*/
int SkinEqualizerWindow::cursorSlot(int x, int y)
{
  for (int which = 0; which <= EQUALIZER_BANDS; which++)
  {
    int at = sliderPosition(which);

    if (x >= at && x <= at + 12 && y >= 39 && y <= 98)
      return SKIN_CURSOR_EQUALIZER_SLIDER;
  }

  /* the button that closes the window */
  if (x >= 264 && x <= 272 && y >= 3 && y <= 12)
    return SKIN_CURSOR_EQUALIZER_CLOSE;

  /* the title of the window drags it, and the button that rolls it up is
     in it */
  if (y >= 0 && y < EQUALIZER_SHADE_HEIGHT && x < 264)
    return SKIN_CURSOR_EQUALIZER_TITLE;

  return SKIN_CURSOR_EQUALIZER_DEFAULT;
}

int SkinEqualizerWindow::sliderPosition(int which)
{
  if (!which)
    return 21;

  return 78 + (which - 1) * 18;
}

void SkinEqualizerWindow::paint(SkinDCHandle dc)
{
  if (!eqBitmap || !equalizer)
    return;

  SkinBitmapHandle old = SkinSelectObject(source, eqBitmap);

  /*
    A window that is rolled up into a bar shows only the bar of its
    title, with the volume and the balance of the sound on it, the same
    way the client of windows does it.
  */
  if (shaded)
  {
    drawShadeBar(dc);
    SkinSelectObject(source, old);
    return;
  }

  /* the background of the window */
  SkinBitBlt(dc, 0, 0, EQUALIZER_WINDOW_WIDTH, EQUALIZER_WINDOW_HEIGHT, source, 0, 0, SRCCOPY);

  /* the title bar of the window */
  SkinBitBlt(dc, 0, 0, EQUALIZER_WINDOW_WIDTH, 14, source, 0,
             active ? EQUALIZER_TITLE_ACTIVE : EQUALIZER_TITLE_INACTIVE, SRCCOPY);

  /* the buttons of the title bar */
  SkinBitBlt(dc, 254, 3, 9, 9, source, 254, EQUALIZER_SHADE_BUTTON, SRCCOPY);
  SkinBitBlt(dc, 264, 3, 9, 9, source, 0,
             EQUALIZER_CLOSE_BUTTON + (pressedClose ? 9 : 0), SRCCOPY);

  drawSwitches(dc);
  drawSliders(dc);
  drawGraph(dc);

  SkinSelectObject(source, old);
}

/*
  The switches of the equalizer: the one that says whether the bands are
  used and the one that says whether the settings of the song are used.
*/
void SkinEqualizerWindow::drawSwitches(SkinDCHandle dc)
{
  int on = equalizer->isEnabled() ? 59 : 0;
  int automatic = equalizer->isAuto() ? 59 : 0;

  SkinBitBlt(dc, 14, EQUALIZER_SWITCH_TOP, EQUALIZER_ON_WIDTH, 12, source,
             10 + on + (pressedSwitch == 1 ? 118 : 0), EQUALIZER_SWITCHES, SRCCOPY);

  SkinBitBlt(dc, 14 + EQUALIZER_ON_WIDTH, EQUALIZER_SWITCH_TOP, EQUALIZER_AUTO_WIDTH, 12, source,
             35 + automatic + (pressedSwitch == 2 ? 118 : 0), EQUALIZER_SWITCHES, SRCCOPY);

  /* the button of the presets, which is drawn in the way that a button
     that is pressed is drawn */
  SkinBitBlt(dc, 217, EQUALIZER_SWITCH_TOP, 44, 12, source,
             224, pressedPresets ? EQUALIZER_PRESETS_PRESSED : EQUALIZER_PRESETS, SRCCOPY);
}

/*
  The sliders of the equalizer: the volume in front of the bands and the
  ten bands themselves.
*/
void SkinEqualizerWindow::drawSliders(SkinDCHandle dc)
{
  for (int which = 0; which <= EQUALIZER_BANDS; which++)
  {
    int value = which ? equalizer->getBand(which - 1) : equalizer->getPreamp();
    int x = sliderPosition(which);

    /* the groove of the slider, in the colour of the value */
    int n = 27 - ((value * 28) / 64);
    if (n < 14)
      SkinBitBlt(dc, x, EQUALIZER_SLIDER_TOP, EQUALIZER_SLIDER_WIDTH, EQUALIZER_SLIDER_HEIGHT,
                 source, 13 + n * 15, EQUALIZER_GROOVES, SRCCOPY);
    else
      SkinBitBlt(dc, x, EQUALIZER_SLIDER_TOP, EQUALIZER_SLIDER_WIDTH, EQUALIZER_SLIDER_HEIGHT,
                 source, 13 + (n - 14) * 15, EQUALIZER_GROOVES_TWO, SRCCOPY);

    /* the thing that is held */
    int y = EQUALIZER_SLIDER_TOP + EQUALIZER_SLIDER_HEIGHT - 12 -
            ((63 - value) * (63 - 11)) / 64;
    SkinBitBlt(dc, x + 1, y, 11, 11, source, 0,
               EQUALIZER_THUMB + (pressedSlider == which ? 12 : 0), SRCCOPY);
  }
}

/*
  The curve of the equalizer.  The line of the volume in front of the
  bands is straight, the curve of the bands is the one that goes through
  the ten bands.
*/
void SkinEqualizerWindow::drawGraph(SkinDCHandle dc)
{
  /* the place of the graph is cleared with the graph of the bitmap */
  SkinBitBlt(dc, EQUALIZER_GRAPH_LEFT, EQUALIZER_GRAPH_TOP,
             EQUALIZER_GRAPH_WIDTH, EQUALIZER_GRAPH_HEIGHT,
             source, 0, EQUALIZER_GRAPH, SRCCOPY);

  /* the line of the volume in front of the bands */
  int preamp = equalizer->getPreamp();
  SkinBitBlt(dc, EQUALIZER_GRAPH_LEFT,
             EQUALIZER_GRAPH_TOP - 1 + EQUALIZER_GRAPH_HEIGHT - (int)(preamp * 19.0f / 64.0f),
             EQUALIZER_GRAPH_WIDTH, 1, source, 0, EQUALIZER_PREAMP_LINE, SRCCOPY);

  /*
    The curve goes through the ten bands.  The points between them are
    found with the spline of the client of windows, so that the curve is
    the same one.
  */
  float keys[12];
  for (int i = 0; i < EQUALIZER_BANDS; i++)
    keys[i + 1] = equalizer->getBand(i) * 19.0f / 64.0f;
  keys[0] = keys[1];
  keys[11] = keys[10];

  int last = -1;
  for (int x = 0; x < 109; x++)
  {
    float value;
    SkinSplinePoint(keys, 12, 1.0f + x / 12.0f, &value);

    int y = (int)value;
    if (y < 0) y = 0;
    if (y > 18) y = 18;

    int at = EQUALIZER_GRAPH_LEFT + 2 + x;
    if (last == -1 || y == last)
    {
      SkinBitBlt(dc, at, EQUALIZER_GRAPH_TOP + y, 1, 1, source,
                 EQUALIZER_CURVE, EQUALIZER_GRAPH + y, SRCCOPY);
    }
    else if (y < last)
    {
      SkinBitBlt(dc, at, EQUALIZER_GRAPH_TOP + y, 1, last - y + 1, source,
                 EQUALIZER_CURVE, EQUALIZER_GRAPH + y, SRCCOPY);
    }
    else
    {
      SkinBitBlt(dc, at, EQUALIZER_GRAPH_TOP + last, 1, y - last + 1, source,
                 EQUALIZER_CURVE, EQUALIZER_GRAPH + last, SRCCOPY);
    }

    last = y;
  }
}

/*
  The names of the presets that are in the file of the presets.
*/
std::vector<std::wstring> SkinEqualizerWindow::getPresetNames() const
{
  if (!presets)
    return std::vector<std::wstring>();

  return presets->list();
}

/*
  The button of the presets opens the menu of them.
*/
void SkinEqualizerWindow::openPresetsMenu(int x, int y)
{
  NSMenu *menu = SkinCreateEqualizerPresetsMenu(this);
  if (!menu)
    return;

  NSWindow *window = (__bridge NSWindow *)hwnd;
  if (!window)
    return;

  NSView *view = window.contentView;
  if (!view)
    return;

  NSPoint place = SkinMenuPlace(view, x, y, isDoubleSize() ? 2 : 1);
  [menu popUpMenuPositioningItem:nil atLocation:place inView:view];
}

/*
  A preset is loaded.
*/
bool SkinEqualizerWindow::loadPreset(const wchar_t *name)
{
  if (!presets || !equalizer || !name)
    return false;

  if (!presets->load(name, equalizer))
    return false;

  refresh();
  return true;
}

/*
  The bands of the equalizer are written into a preset.
*/
void SkinEqualizerWindow::savePreset(const wchar_t *name)
{
  if (!presets || !equalizer || !name)
    return;

  presets->save(name, equalizer);
}

/*
  A preset is taken out of the file.
*/
void SkinEqualizerWindow::deletePreset(const wchar_t *name)
{
  if (!presets || !name)
    return;

  presets->remove(name);
}

/*
  The bands of the equalizer are read out of a file of the client of
  windows.  The file has the shape of the file of the presets of the
  client of windows, and the preset of it that is named "Entry1" is the
  one that is taken.
*/
bool SkinEqualizerWindow::loadFromFile(const wchar_t *file)
{
  if (!presets || !equalizer || !file)
    return false;

  if (!presets->loadFrom(file, L"Entry1", equalizer))
    return false;

  refresh();
  return true;
}

/*
  The bands of the equalizer are written into a file of the client of
  windows, under the name of "Entry1".
*/
void SkinEqualizerWindow::saveToFile(const wchar_t *file)
{
  if (!presets || !equalizer || !file)
    return;

  presets->saveTo(file, L"Entry1", equalizer);
}

/*
  The name of the song that plays.
*/
const wchar_t *SkinEqualizerWindow::getSongName() const
{
  static wchar_t name[512];

  if (!playback)
    return nullptr;

  Playlist *list = playback->getPlaylist();
  int current = list->getCurrent();
  if (current < 0)
    return nullptr;

  const wchar_t *file = list->getFile(current);
  if (!file || !file[0])
    return nullptr;

  const wchar_t *at = file;
  for (const wchar_t *at2 = file; *at2; at2++)
  {
    if (*at2 == L'/' || *at2 == L'\\')
      at = at2 + 1;
  }

  size_t length = wcslen(at);
  if (length >= sizeof(name) / sizeof(name[0]))
    length = sizeof(name) / sizeof(name[0]) - 1;

  memcpy(name, at, length * sizeof(wchar_t));
  name[length] = 0;

  return name;
}

/*
  The preset of the song that plays is loaded.
*/
bool SkinEqualizerWindow::loadSongPreset()
{
  if (!presets || !equalizer)
    return false;

  const wchar_t *name = getSongName();
  if (!name)
    return false;

  if (!presets->loadAuto(name, equalizer))
    return false;

  refresh();
  return true;
}

/*
  The preset of the song that plays is saved.
*/
void SkinEqualizerWindow::saveSongPreset()
{
  if (!presets || !equalizer)
    return;

  const wchar_t *name = getSongName();
  if (!name)
    return;

  presets->saveSong(name, equalizer);
}

/*
  The preset of the song that plays is taken out.
*/
void SkinEqualizerWindow::deleteSongPreset()
{
  if (!presets)
    return;

  const wchar_t *name = getSongName();
  if (!name)
    return;

  presets->removeSong(name);
}

/*
  The bar of a window of the equalizer that is rolled up.  It has the
  volume and the balance of the sound on it.
*/
void SkinEqualizerWindow::drawShadeBar(SkinDCHandle dc)
{
  if (!eqExBitmap)
  {
    /* the skin has no bar of its own, so the title bar is used */
    SkinBitBlt(dc, 0, 0, EQUALIZER_WINDOW_WIDTH, 14, source, 0,
               active ? EQUALIZER_TITLE_ACTIVE : EQUALIZER_TITLE_INACTIVE, SRCCOPY);
    return;
  }

  SkinBitmapHandle old = SkinSelectObject(source, eqExBitmap);

  /* the bar itself */
  SkinBitBlt(dc, 0, 0, EQUALIZER_WINDOW_WIDTH, 14, source, 0, active ? 0 : 15, SRCCOPY);

  /* the handle of the volume */
  int at = 63 + (94 * volume) / 255;
  int x = (volume * 3) / 256;
  SkinBitBlt(dc, at - 2, 4, 3, 7, source, x * 3 + 1, 30, SRCCOPY);

  /* the handle of the balance */
  at = 166 + (39 * (balance + 128)) / 255;
  x = ((balance + 128) * 3) / 256;
  SkinBitBlt(dc, at - 2, 4, 3, 7, source, x * 3 + 11, 30, SRCCOPY);

  SkinSelectObject(source, old);

  /*
    The buttons of the bar come out of the bitmap of the bar, the same
    way the client of windows draws them: the one that makes the window
    the size it was and the one that closes it.
  */
  SkinBitmapHandle bar = SkinSelectObject(source, eqExBitmap);
  SkinBitBlt(dc, 254, 3, 9, 9, source, 1, 47, SRCCOPY);
  SkinBitBlt(dc, 264, 3, 9, 9, source, 11, 38, SRCCOPY);
  SkinSelectObject(source, bar);
}

/*
  The window of the equalizer rolls up into a bar, or it comes back from
  the bar.
*/
void SkinEqualizerWindow::toggleShade()
{
  int oldHeight = getHeight();

  shaded = !shaded;

  int newHeight = (shaded ? EQUALIZER_SHADE_HEIGHT : EQUALIZER_WINDOW_HEIGHT) *
                  (isDoubleSize() ? 2 : 1);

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
    setSize(EQUALIZER_WINDOW_WIDTH, EQUALIZER_SHADE_HEIGHT);
  else
    setSize(EQUALIZER_WINDOW_WIDTH, EQUALIZER_WINDOW_HEIGHT);

  refresh();
}

/*
  The mouse of the equalizer.  The type of the event is 1 for a press, 0
  for a move and -1 for a release.
*/
/*
  A double click on the title of the window rolls it up into a bar, the
  same way the client of windows does it.
*/
void SkinEqualizerWindow::doubleClick(int x, int y, int flags)
{
  (void)flags;

  if (y <= 14 && x < 252)
    toggleShade();
}

void SkinEqualizerWindow::mouseEvent(int x, int y, int type, int flags)
{
  if (!equalizer)
    return;

  bool shift = (flags & MK_SHIFT) != 0;

  /*
    The bar of a window that is rolled up has the volume and the balance
    of the sound on it, and they can be moved with the mouse, the same
    way the client of windows moves them.
  */
  if (shaded && y >= 3 && y <= 11)
  {
    if (x >= 61 && x <= 162)
    {
      /* the volume of the sound */
      if (type == 1)
        pressedControl = 1;

      if (pressedControl == 1)
      {
        int at = x - 61;
        if (at < 0) at = 0;
        if (at > 96) at = 96;

        volume = (at * 255) / 96;

        if (playback)
          playback->setVolume(volume);
      }

      if (type == -1)
        pressedControl = 0;

      return;
    }

    if (x >= 163 && x <= 206)
    {
      /* the balance of the sound */
      if (type == 1)
        pressedControl = 2;

      if (pressedControl == 2)
      {
        int at = x - 164;
        if (at < 0) at = 0;
        if (at > 42) at = 42;

        int pan = (at * 255) / 42 - 127;
        if (pan > 127) pan = 127;

        /* the middle of the balance is the one that does not change the
           sound, unless the shift key is held down */
        if (!shift && pan < 9 && pan > -9)
          pan = 0;

        balance = pan;

        if (playback)
          playback->setBalance(pan);
      }

      if (type == -1)
        pressedControl = 0;

      return;
    }
  }

  /*
    The button that rolls the window up into a bar, and the button that
    closes it.
  */
  if (x >= 253 && x <= 273 && y >= 3 && y <= 12)
  {
    if (type == 1)
      pressedClose = true;
    else if (type == -1 && pressedClose)
    {
      pressedClose = false;

      if (x >= 264)
      {
        if (onClose)
          onClose(closeContext);
      }
      else
        toggleShade();
    }
    return;
  }
  pressedClose = false;

  /* the switches of the equalizer */
  if (x >= 14 && x <= 14 + EQUALIZER_ON_WIDTH + EQUALIZER_AUTO_WIDTH &&
      y >= EQUALIZER_SWITCH_TOP && y <= EQUALIZER_SWITCH_TOP + 12)
  {
    int which = (x >= 14 + EQUALIZER_ON_WIDTH) ? 2 : 1;

    if (type == 1)
      pressedSwitch = which;
    else if (type == -1 && pressedSwitch == which)
    {
      pressedSwitch = 0;

      if (which == 1)
        equalizer->setEnabled(!equalizer->isEnabled());
      else
        equalizer->setAuto(!equalizer->isAuto());
    }
    else if (type == 0)
      pressedSwitch = 0;

    return;
  }
  pressedSwitch = 0;

  /*
    The quick buttons of the equalizer put all the bands of the sound at
    the same place.
  */
  if (x >= 42 && x <= 67 &&
      (y >= 33 && y <= 42 || y >= 65 && y <= 74 || y >= 92 && y <= 101))
  {
    if (type == 1)
      pressedQuick = 1;
    else if (type == -1 && pressedQuick)
    {
      pressedQuick = 0;

      int value;
      if (y <= 42)
        value = 0;
      else if (y <= 74)
        value = EQUALIZER_MIDDLE;
      else
        value = 63;

      /* every band of the sound goes to the same place */
      for (int band = 0; band < EQUALIZER_BANDS; band++)
        equalizer->setBand(band, value);

      refresh();
    }
    else if (type == 0)
      pressedQuick = 0;

    return;
  }
  pressedQuick = 0;

  /*
    The button of the presets opens the menu of them when the mouse comes
    up over it.
  */
  if (x >= 217 && x <= 217 + 44 && y >= EQUALIZER_SWITCH_TOP && y <= EQUALIZER_SWITCH_TOP + 12)
  {
    if (type == 1)
    {
      if (!pressedPresets)
      {
        pressedPresets = true;
        refresh();
      }
    }
    else if (type == -1)
    {
      if (pressedPresets)
      {
        pressedPresets = false;
        refresh();
      }

      openPresetsMenu(x, y);
    }
    else if (type == 0 && pressedPresets)
    {
      /* the mouse has gone out of the button */
      pressedPresets = false;
      refresh();
    }

    return;
  }

  if (pressedPresets)
  {
    pressedPresets = false;
    refresh();
  }

  /* the sliders of the equalizer */
  for (int which = 0; which <= EQUALIZER_BANDS; which++)
  {
    int at = sliderPosition(which);

    /*
      The slider that the mouse holds down keeps the mouse, when the mouse comes out of the slider.
    */
    bool held = (pressedSlider == which);

    if (!held && (x < at || x > at + 12 || y < 39 || y > 98))
      continue;

    int value = which ? equalizer->getBand(which - 1) : equalizer->getPreamp();

    if (type == 1 || held)
    {
      /* the place of the mouse in the slider is remembered, so that the
         slider does not jump under the mouse */
      int p = 63 - 12 - ((63 - value) * (63 - 11)) / 64;
      if (type == 1)
      {
        if (y - 39 >= p - 1 && y - 39 < p + 11)
          clickOffset = y - 39 - p;
        else
          clickOffset = 5;
      }

      int d = ((y - clickOffset - 39) * 64) / (63 - 11);
      if (d < 0) d = 0;
      if (d > 63) d = 63;

      /* the middle of the slider is the one that does not change the sound */
      if (!shift && d >= 30 && d <= 32)
        d = EQUALIZER_MIDDLE;

      if (which)
        equalizer->setBand(which - 1, d);
      else
        equalizer->setPreamp(d);

      /* the value of the band is shown in the window of the player, the
         same way the client of windows shows it there */
      showEqValue(which, d);
    }

    if (type == 1)
      pressedSlider = which;
    else if (type == -1)
    {
      pressedSlider = -1;

      /* the name of the song comes back to the window of the player */
      if (onEqValue)
        onEqValue(eqValueContext, nullptr);
    }

    return;
  }

  if (type == -1)
  {
    pressedSlider = -1;

    /* the name of the song comes back to the window of the player */
    if (onEqValue)
      onEqValue(eqValueContext, nullptr);
  }
}

/*
  The value of a band of the sound is written out.
*/
/*
  The wheel of the mouse makes the sound of the player louder or
  quieter.
*/
void SkinEqualizerWindow::wheelEvent(int delta)
{
  if (!playback)
    return;

  int notches = delta / WHEEL_DELTA;
  if (!notches)
    return;

  int volume = playback->getVolume() + notches * 4;
  if (volume > 255) volume = 255;
  if (volume < 0) volume = 0;

  playback->setVolume(volume);
}

/*
  The keys of the keyboard move the bands of the sound.
*/
void SkinEqualizerWindow::keyPressed(wchar_t key, int flags)
{
  (void)flags;

  if (!equalizer)
    return;

  switch (key)
  {
    case 'A':
      /* the settings of the song are used, or they are not */
      equalizer->setAuto(!equalizer->isAuto());
      return;

    case 'N':
      /* the bands of the sound are used, or they are not */
      equalizer->setEnabled(!equalizer->isEnabled());
      return;

    case 'S':
    {
      /* the menu of the presets of the equalizer opens */
      int at = sliderPosition(0) - 24;
      openPresetsMenu(at, 38);
      return;
    }
  	default:
  		break;
  }

  /* the band of the sound that the key belongs to */
  int band = -1;
  int step = 0;

  switch (key)
  {
    case 'Q': band = 0; step = -2; break;
    case 'W': band = 1; step = -2; break;
    case 'E': band = 2; step = -2; break;
    case 'R': band = 3; step = -2; break;
    case 'T': band = 4; step = -2; break;
    case 'Y': band = 5; step = -2; break;
    case 'U': band = 6; step = -2; break;
    case 'I': band = 7; step = -2; break;
    case 'O': band = 8; step = -2; break;
    case 'P': band = 9; step = -2; break;
    case '1': band = 0; step = 2; break;
    case '2': band = 1; step = 2; break;
    case '3': band = 2; step = 2; break;
    case '4': band = 3; step = 2; break;
    case '5': band = 4; step = 2; break;
    case '6': band = 5; step = 2; break;
    case '7': band = 6; step = 2; break;
    case '8': band = 7; step = 2; break;
    case '9': band = 8; step = 2; break;
    case '0': band = 9; step = 2; break;
  	default:
  		break;
  }

  if (band < 0)
    return;

  int value = equalizer->getBand(band) + step;
  if (value < 0) value = 0;
  if (value > 64) value = 64;

  equalizer->setBand(band, value);

  /* the value of the band is shown in the window of the player */
  showEqValue(band + 1, value);
}

/*
  The keys of the keyboard that have no letter of them: the volume in
  front of the bands, the balance of the sound.
*/
void SkinEqualizerWindow::keyDown(int key, int flags)
{
  (void)flags;

  if (!equalizer)
    return;

  switch (key)
  {
    case VK_TAB:
    {
      /* the volume in front of the bands goes down */
      int value = equalizer->getPreamp() - 2;
      if (value < 0) value = 0;

      equalizer->setPreamp(value);
      showEqValue(0, value);
      return;
    }

    case VK_OEM_3:
    {
      /* the volume in front of the bands goes up */
      int value = equalizer->getPreamp() + 2;
      if (value > 64) value = 64;

      equalizer->setPreamp(value);
      showEqValue(0, value);
      return;
    }

    case VK_LEFT:
    case VK_RIGHT:
    {
      /* the balance of the sound goes to the left or to the right */
      if (!playback)
        return;

      int pan = playback->getBalance();
      pan += (key == VK_LEFT) ? -4 : 4;

      if (pan < -128) pan = -128;
      if (pan > 127) pan = 127;

      /* the middle of the balance is the one that does not change the
         sound */
      if (pan < 20 && pan > -20)
        pan = 0;

      playback->setBalance(pan);
      return;
    }
  	default:
  		break;
  }
}

/*
  The menu of the window opens with the right button of the mouse: the
  switches of the equalizer have a menu of their own, and the rest of
  the window has the menu of the player.
*/
void SkinEqualizerWindow::rightMouseDown(int x, int y, int flags)
{
  (void)flags;

  if (!equalizer)
    return;

  /* the switches of the equalizer have a menu of their own */
  if (x >= 14 && x <= 14 + EQUALIZER_ON_WIDTH + EQUALIZER_AUTO_WIDTH &&
      y >= EQUALIZER_SWITCH_TOP && y <= EQUALIZER_SWITCH_TOP + 12)
  {
    bool automatic = (x >= 14 + EQUALIZER_ON_WIDTH);

    NSMenu *menu = [[NSMenu alloc] init];

    if (automatic)
      [menu addItemWithTitle:@"EQ autoloading enabled" action:@selector(toggleEqualizerAuto:) keyEquivalent:@""];
    else
      [menu addItemWithTitle:@"EQ enabled" action:@selector(toggleEqualizerEnabled:) keyEquivalent:@""];

    openMenu(menu, x, y);
    menuOpened = true;
  }
}

void SkinEqualizerWindow::popupMenu(int x, int y)
{
  /* the menu of a switch of the window has been opened already */
  if (menuOpened)
  {
    menuOpened = false;
    return;
  }

  if (!mainWindow)
    return;

  openMenu(SkinCreatePlayerMenu(mainWindow), x, y);
}

void SkinEqualizerWindow::showEqValue(int which, int value)
{
  if (!onEqValue)
    return;

  /* the bands of the sound, in the scale of the client of windows */
  static const wchar_t *bands[11] =
  {
    L"Preamp",
    L"70", L"180", L"320", L"600",
    L"1", L"3", L"6", L"12", L"14", L"16"
  };

  /* the middle of the band is the one that does not change the sound */
  float db = (float)value;
  db -= 31.5f;
  db /= 31.5f;
  db *= -12.0f;

  if (db >= -0.32f && db <= 0.32f)
    db = 0.0f;

  const wchar_t *unit;
  if (which == 0) unit = L"";
  else if (which < 5) unit = L"Hz";
  else unit = L"kHz";

  /*
    The text is made out of its parts, for the wide functions of the
    printf of the system on macOS turn the wide strings into the letters
    of the locale, and they fail when they are not of it.
  */
  std::wostringstream out;
  out << L"EQ: " << bands[which] << unit << L": "
      << (db >= 0.0f ? L"+" : L"")
      << std::fixed << std::setprecision(1) << db << L" dB";

  onEqValue(eqValueContext, out.str().c_str());
}
