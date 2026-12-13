/*
  The window of the equalizer of the player.

  This is the equalizer of the classic client of winamp: the window is
  drawn out of the bitmap of the skin, and the mouse moves the bands of
  the equalizer.
*/

#ifndef NULLSOFT_WINAMP_SKIN_EQUALIZER_WINDOW_H
#define NULLSOFT_WINAMP_SKIN_EQUALIZER_WINDOW_H

#include "skin_panel_window.h"

#include "../playback/equalizer.h"
#include "../playback/eq_presets.h"
#include "../playback/playback.h"

class SkinWindow;

/* the size of the window of the equalizer */
#define EQUALIZER_WINDOW_WIDTH  275
#define EQUALIZER_WINDOW_HEIGHT 116

/* the size of the window of the equalizer when it is rolled up */
#define EQUALIZER_SHADE_HEIGHT  14

class SkinEqualizerWindow : public SkinPanelWindow
{
public:
  SkinEqualizerWindow();
  virtual ~SkinEqualizerWindow();

  /* loads the bitmap of the equalizer out of the skin */
  bool load(const wchar_t *directory, const wchar_t *builtinDirectory);

  /*
    The bitmap of the equalizer is read out of the skin again, for the
    skin of the player has been changed.
  */
  bool reload(const wchar_t *directory, const wchar_t *builtinDirectory);

  /* the bitmap of the equalizer is let go */
  void unload();

  /* the equalizer that the window shows */
  void setEqualizer(Equalizer *equalizer) { this->equalizer = equalizer; }

  /* the engine that plays the songs, for the preset of the song */
  void setPlayback(Playback *playback) { this->playback = playback; }

  /*
    The volume and the balance of the sound of the player are put into
    the window, the same way the client of windows does it.
  */
  void setSound(int volume, int balance)
  {
    this->volume = volume;
    this->balance = balance;
  }

  /*
    The presets of the equalizer are kept in a file, the same way the
    client of windows keeps them.
  */
  void setPresets(EqPresets *presets) { this->presets = presets; }

  /*
    The button of the presets opens the menu of them, the same way the
    client of windows opens it.
  */
  void openPresetsMenu(int x, int y);

  /* a preset is loaded, saved or taken out */
  bool loadPreset(const wchar_t *name);
  void savePreset(const wchar_t *name);
  void deletePreset(const wchar_t *name);

  /*
    The bands of the equalizer are read out of a file of the client of
    windows and written into one, the same way it does it with the
    files of the presets.
  */
  bool loadFromFile(const wchar_t *file);
  void saveToFile(const wchar_t *file);

  /*
    The preset of the song that plays is loaded, saved or taken out, the
    same way the client of windows does it.
  */
  bool loadSongPreset();
  void saveSongPreset();
  void deleteSongPreset();

  /* the name of the song that plays */
  const wchar_t *getSongName() const;

  /* the names of the presets that are in the file */
  std::vector<std::wstring> getPresetNames() const;

  /*
    The window rolls up into a bar, or it comes back from the bar, the
    same way the client of windows does it.
  */
  void toggleShade();
  bool isShaded() const { return shaded; }

  /* the window is closed by the button of its title bar */
  /*
    The value of a band of the sound is shown in the window of the player,
    the same way the client of windows shows it there.
  */
  void setOnEqValue(void (*onEqValue)(void *, const wchar_t *), void *context)
  {
    this->onEqValue = onEqValue;
    this->eqValueContext = context;
  }

  /*
    The window of the player, for the menu of it that opens with the
    right button of the mouse.
  */
  void setMainWindow(SkinWindow *window) { this->mainWindow = window; }

  void setOnClose(void (*onClose)(void *), void *context)
  {
    this->onClose = onClose;
    this->closeContext = context;
  }

protected:
  void paint(SkinDCHandle dc);
  void mouseEvent(int x, int y, int type, int flags);

  /* the tip of the thing that is under the mouse of the user */
  const wchar_t *tooltipText(int x, int y);

  /* the pointer of the mouse over the thing of the window */
  int cursorSlot(int x, int y);

public:
  /* the bands of the equalizer are the ones of the standard */
  void setIsoFrequencies(bool iso) { isoFrequencies = iso; }

protected:
  void doubleClick(int x, int y, int flags);

  /* the keys of the keyboard do their work in the window */
  void keyPressed(wchar_t key, int flags);
  void keyDown(int key, int flags);

  /* the wheel of the mouse makes the sound louder or quieter */
  void wheelEvent(int delta);

  /* the menu of the window opens with the right button of the mouse */
  void popupMenu(int x, int y);
  void rightMouseDown(int x, int y, int flags);

  /* the value of a band of the sound is written out */
  void showEqValue(int which, int value);
  int getTitleHeight() { return 14; }

  /* the buttons of the title bar of the window */
  bool isTitleBarButton(int x, int y)
  {
    return x >= 253 && x <= 273 && y >= 3 && y <= 12;
  }

private:
  /* the drawing of the pieces of the window */
  void drawTitleBar(SkinDCHandle dc);
  void drawShadeBar(SkinDCHandle dc);
  void drawSwitches(SkinDCHandle dc);
  void drawSliders(SkinDCHandle dc);
  void drawGraph(SkinDCHandle dc);

  /* the place of the sliders */
  static int sliderPosition(int which);

  /* the bitmap of the equalizer */
  SkinBitmapHandle eqBitmap;

  /* the bitmap of the bar of a window that is rolled up */
  SkinBitmapHandle eqExBitmap;

  /* the context the bitmap of the equalizer is put into */
  SkinDCHandle source;

  /* the equalizer that the window shows */
  Equalizer *equalizer;

  /* the bands of the equalizer are the ones of the standard */
  bool isoFrequencies;

  /* the engine that plays the songs */
  Playback *playback;

  /*
    The volume and the balance of the sound of the player.  They are on
    the bar of a window that is rolled up.
  */
  int volume;
  int balance;

  /* the presets of the equalizer */
  EqPresets *presets;

  /* the thing that is pressed */
  int pressedSlider;
  int pressedSwitch;

  /* the button of the presets is pressed */
  bool pressedPresets;

  /* the quick button of the equalizer is pressed */
  bool pressedQuick;

  /* the value of the band of the sound is shown in the window of the player */
  void (*onEqValue)(void *, const wchar_t *);
  void *eqValueContext;
  bool pressedClose;

  /* the window is rolled up into a bar */
  bool shaded;

  /* the place the mouse was put down on a slider */
  int clickOffset;

  /* the window is closed */
  void (*onClose)(void *);
  void *closeContext;

  /* the window of the player, for the menu of it */
  SkinWindow *mainWindow;

  /* the volume or the balance of the sound in the bar of a window that
     is rolled up is held by the mouse */
  int pressedControl;
};

#endif
