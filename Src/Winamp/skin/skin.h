/*
  The classic skin of winamp on macOS.

  This is the skin renderer of the desktop client: it loads the bitmaps
  of a skin, draws the main window of the player out of them and keeps
  track of the mouse, so that the controls of the skin work.

  The drawing follows the original code of the client: the same bitmaps,
  the same places and the same sizes.  The differences are in the way the
  pixels are put on the display: on windows the skin is drawn into a
  device context and blitted onto the window, here it is drawn into a
  buffer of its own that is put on the display when the window paints.
*/

#ifndef NULLSOFT_WINAMP_SKIN_H
#define NULLSOFT_WINAMP_SKIN_H

#include <wchar.h>

#include "../platform/mac/win_gdi.h"
#include "../playback/spectrum.h"
#include "skin_files.h"

/* the size of the main window of the player */
#define SKIN_WINDOW_WIDTH  275
#define SKIN_WINDOW_HEIGHT 116

/* the height of the window when it is rolled up into a bar */
#define SKIN_WINDOW_SHADE_HEIGHT 14

/*
  How much the bars of the analyser fall when the sound is less, and how
  much faster the mark of the top of them falls, the same way the client
  of windows lets them fall.
*/
#define ANALYSER_FALLOFF      12
#define ANALYSER_PEAK_FALLOFF 1.1f

/* the state of the player that the skin shows */
struct SkinState
{
  /* the song that is playing */
  wchar_t songTitle[512];

  /* the value of a band of the sound is shown in the place of the name
     of the song while the mouse is on the band of the equalizer */
  wchar_t eqValue[128];

  /* the error of the song that cannot be played is shown in the place
     of the name of the song */
  wchar_t errorText[256];

  wchar_t songInfo[512];

  /* the time of the song, in minutes and seconds */
  int minutes;
  int seconds;

  /* the length of the song, in seconds, -1 when it is not known */
  int songLength;

  /*
    The font of the skin is used for the name of the song, the same way
    the client of windows does it when the option of it is on.  The name
    of the song is written with a font of the system when it is off.
  */
  bool skinFont;

  /* the place of the song in the list of the songs, one for the first */
  int songNumber;

  /* the place of the song in the list of the songs is shown with the
     name of it, the same way the client of windows does it */
  bool showSongNumber;

  /* the bitrate and the samplerate of the song */
  int bitrate;
  int mixrate;

  /* the position in the song, from 0 to 256 */
  int position;

  /* the height of the bands of the spectrum of the sound */
  int spectrum[SPECTRUM_BANDS];

  /* the shape of the sound, for the oscilloscope */
  int waveform[SPECTRUM_BANDS];

  /*
    The way the visualiser shows the sound: 0 is nothing, 1 is the
    bands of the spectrum and 2 is the shape of the sound, the same way
    the client of windows has them.
  */
  int analyserMode;

  /*
    A plugin of the visualiser draws the sound of the song in a window of
    its own, the same way the client of windows lets it do it.  Then the
    analyser of the player is not drawn.
  */
  int visPlugin;

  /*
    The window of the player is in front of the other windows.  The bar
    of its title is drawn in a different way when it is not, the same way
    the client of windows draws it.
  */
  int active;

  /*
    The bar of the title of the window is dimmed when the window is not
    in front, the same way the client of windows dims it when the
    option of it is on.
  */
  bool dimTitleBar;

  /*
    The bar of the buttons at the left of the window is shown, the same
    way the client of windows shows it when the option of it is on.
  */
  bool showClutterBar;

  /*
    The secret word of the client of windows is written in the window of
    the player, the bar of its title is drawn in another way then, the
    same way the client of windows draws it.
  */
  int egg;

  /*
    The way the bands of the spectrum are drawn: the colour of them is
    the normal one, the fire of the client of windows or the line of it.
  */
  int analyserStyle;

  /* the speed of the fall of the bands, from 0 to 4 */
  int analyserFalloff;

  /* the mark of the top of the bands is shown */
  int analyserPeaks;

  /* the speed of the fall of the mark of the top, from 0 to 4 */
  int analyserPeakFalloff;

  /* every band of the spectrum is a bar of its own */
  int analyserWideBands;

  /*
    The way the shape of the sound is drawn: the points of it, the lines
    between them or the whole of it.
  */
  int oscilloscopeStyle;

  /* the volume, from 0 to 255 */
  int volume;

  /* the balance, from -127 to 127 */
  int balance;

  /* what the player is doing: 0 is nothing, 1 is play, 2 is stop, 4 is pause */
  int playState;

  /* the switches of the player */
  int shuffle;
  int repeat;

  /* the list of the songs does not go on by itself when the song is over */
  int manualAdvance;

  /* the wheel of the mouse does not make the sound of the player louder */
  int noMouseWheel;

  /* the songs that are taken out of the disk go to the bin of the trash */
  int recycleBin;

  /* the number of the song is written in front of its name in the list */
  int showNumbersInPlaylist;
  int zeroPadNumbers;

  /* the way the list of the songs is written */
  int playlistFontSize;     /* the size of the font of the names of the songs */
  int playlistCustomFont;   /* the font of the names is the one that is chosen */
  int playlistScrollSize;   /* the size of the bar that scrolls the list */
  int playlistDirection;    /* 0 is automatic, 1 is from the left, 2 is from the right */
  int playlistWheelDouble;  /* the wheel of the mouse scrolls two lines at a time */
  wchar_t playlistFontName[64];  /* the name of the font of the names of the songs */
  int eqOpen;
  int plOpen;
  int monoStereo;   /* 0 is none, 1 is mono, 2 is stereo */

  /* the options that change the way the skin is drawn */
  int doubleSize;
  int windowShade;
  int bigFont;
  int timeLeftMode;  /* when it is set, the time that is left is shown */
  int autoScroll;

  /* the window of the player follows the mouse from any place of it */
  int easyMove;

  /* the window of the player is always in front of the other windows */
  int alwaysOnTop;

  /* the windows of the player are put against each other when they are moved */
  int snap;

  /* the distance of the putting together of the windows, in pixels */
  int snapLength;

  /* the tips of the windows of the player are shown */
  int tooltips;

  /* the pointers of the mouse are the ones of the skin */
  int skinnedCursors;

  /* the bands of the equalizer are the ones of the client of windows or
     the ones of the standard */
  int eqFrequencies;

  /* the button of the clutter bar that is held down */
  int pressedClutter;
};

/* the buttons of the transport of the player */
#define SKIN_BUTTON_PREVIOUS 0
#define SKIN_BUTTON_PLAY     1
#define SKIN_BUTTON_PAUSE    2
#define SKIN_BUTTON_STOP     3
#define SKIN_BUTTON_NEXT     4
#define SKIN_BUTTON_EJECT    5

/* the number of the buttons of the transport */
#define SKIN_BUTTON_COUNT    5

/*
  The things the mouse can do on the window.

  The buttons of the transport have their own range, because there are
  five of them and the other things have one code each.
*/
#define SKIN_ACTION_NONE     0
#define SKIN_ACTION_VOLUME   1
#define SKIN_ACTION_BALANCE  2
#define SKIN_ACTION_POSITION 3
#define SKIN_ACTION_SHUFFLE  4
#define SKIN_ACTION_REPEAT   5
#define SKIN_ACTION_EQ       6
#define SKIN_ACTION_PL       7
#define SKIN_ACTION_CLOSE    8
#define SKIN_ACTION_MINIMIZE 9
#define SKIN_ACTION_SHADE    10
#define SKIN_ACTION_MENU     11
#define SKIN_ACTION_DRAG     12   /* the title bar drags the window */
#define SKIN_ACTION_EJECT    13
#define SKIN_ACTION_ANALYSER 14  /* the visualiser changes the way it shows the sound */
#define SKIN_ACTION_TIME     15  /* the time of the song is gone or it is left */
#define SKIN_ACTION_ABOUT    16  /* the little light in the corner of the window */

/* the buttons of the clutter bar: the code is this one plus the number */
#define SKIN_ACTION_CLUTTER  200

/* the buttons of the transport: the code is this one plus the number */
#define SKIN_ACTION_BUTTON  100

/* the shape of the window, from the region.txt of the skin */
struct SkinRegion
{
  /* the points of the outline */
  int *points;
  int numPoints;
};

class SkinRenderer
{
public:
  SkinRenderer();
  ~SkinRenderer();

  /*
    Loads the skin of a directory.  When the directory does not hold a
    skin, the skin that is built into the player is used.
  */
  bool load(const wchar_t *directory, const wchar_t *builtinDirectory);

  /* frees the skin */
  void unload();

  bool isLoaded() const { return loaded; }

  /* the state of the player that the skin shows */
  SkinState *getState() { return &state; }
  const SkinState *getState() const { return &state; }

  /* draws the whole window into the device context */
  void paint(SkinDCHandle dc);

  /*
    The buffer the window is drawn into, at the size of the client of
    windows.  A window that is twice the size is made out of it, the
    same way the client of windows makes it.
  */
  SkinDCHandle getBuffer() const { return buffer; }

  /* the window is rolled up into a bar */
  bool isShaded() const { return state.windowShade != 0; }

  /* the name of the song scrolls a little */
  void advanceSongScroll();

  /* draws the window again, after the state of the player has changed */
  void refresh();

  /*
    The mouse.  The type of the event is 1 for a press, 0 for a move and
    -1 for a release.  The flags are the ones of the windows: the low
    byte has the buttons that are held down.
  */
  void mouseEvent(int x, int y, int type, int flags);

  /* the shape of the window */
  const SkinRegion *getRegion() const { return &region; }

  /*
    The shape of the window as a path of CoreGraphics, for the window
    server.  The points are in the coordinates of the window, with the
    origin in the top left corner, the same as the regions of the windows
    of the windows.
  */
  CGPathRef createRegionPath() const;

  /* the action that the mouse does on a place of the window */
  int hitTest(int x, int y) const;

  /* the button of the transport that is held down, -1 when none is */
  int getPressedButton() const { return pressedButton; }

  /* the switches of the player that are held down */
  bool isPressedShuffle() const { return pressedShuffle; }
  bool isPressedRepeat() const { return pressedRepeat; }
  bool isPressedEq() const { return pressedEq; }
  bool isPressedPl() const { return pressedPl; }
  bool isPressedEject() const { return pressedEject; }

  /* true while the bar of the place in the song is being dragged */
  bool isDraggingPosition() const { return draggingPosition; }

  /*
    The analyser of the sound is drawn in the place that is given, for
    the window of the list that has a little analyser of its own.
  */
  void drawSpectrum(SkinDCHandle dc, int left, int top, int width, int height, bool withBackground);

  /* only the analyser of the window is drawn again */
  void drawAnalyser()
  {
    if (!loaded || !buffer)
      return;

    /* a plugin of the visualiser draws the sound in a window of its own */
    if (state.visPlugin)
      return;

    drawSpectrum(buffer, 24, 43, 76, 16, true);
  }

  /* only the clutter bar of the window is drawn again */
  void drawClutter()
  {
    if (!loaded || !buffer)
      return;

    drawClutterBar();
  }

  /*
    Writes the text with the font of the skin into a context of its own,
    so that the windows that are not the window of the player can write
    with it too, the same way the client of windows does it.
  */
  void drawFontTextTo(SkinDCHandle dc, const wchar_t *text, int left, int right, int top);

private:
  /* the drawing */
  void readFont();
  void drawTitleBar();
  void drawShadeBar();
  void drawShadeSongName();
  void drawShadeTime();
  void drawFontText(const wchar_t *text, int left, int right, int top, int position);
  void drawTitleButtons();
  void drawClutterBar();
  void drawSongName();
  void drawTime();
  void drawPlayIcon();
  void drawButtonBar();
  void drawPositionBar();
  void drawVolumeBar();
  void drawBalanceBar();
  void drawShuffle();
  void drawRepeat();
  void drawEqPlButtons();
  void drawMonoStereo();
  void drawBitMixRate();
  void drawEject();

  /* the mouse */
  void handleMouse(int x, int y, int type, int flags);

  /* the bitmaps of the skin */
  bool loadBitmaps(const wchar_t *directory, const wchar_t *builtinDirectory);
  bool loadRegion(const wchar_t *directory);

  /* the character of the font of the skin */
  static void getXYFromChar(wchar_t c, int *x, int *y);

  /* the buffer the skin is drawn into */
  SkinDCHandle buffer;

  /* the context the bitmaps of the skin are put into */
  SkinDCHandle source;

  /* the bitmap the window is drawn into */
  SkinBitmapHandle backBuffer;

  /* the bitmaps of the skin */
  SkinBitmapHandle mainBitmap;
  SkinBitmapHandle titleBarBitmap;
  SkinBitmapHandle fontBitmap;
  SkinBitmapHandle numbersBitmap;
  SkinBitmapHandle buttonsBitmap;
  SkinBitmapHandle playPauseBitmap;
  SkinBitmapHandle shuffleRepeatBitmap;
  SkinBitmapHandle monoStereoBitmap;
  SkinBitmapHandle volumeBitmap;
  SkinBitmapHandle balanceBitmap;
  SkinBitmapHandle positionBitmap;

  /* the state of the player */
  SkinState state;

  /* the shape of the window */
  SkinRegion region;

  /* the state of the mouse */
  int mouseX, mouseY;
  int mouseType;
  int mouseFlags;
  bool draggingVolume;
  bool draggingBalance;
  bool draggingPosition;
  int dragOffset;

  /* the place of the name of the song, when it scrolls */
  int songScrollPosition;
  int songScrollWidth;

  /* the length of the text of the song and of the sign between the two
     copies of it, the place of the text goes back to the beginning
     when it has gone that far */
  int songScrollLength;

  /* the place of the name of the song in the bar of a window that is
     rolled up, and the length of the text that scrolls there */
  int shadeScrollPosition;
  int shadeScrollLength;

  /* the mouse has hold of the name of the song and can drag it */
  bool draggingSongName;
  int songNameDragX;

  /* the scroll of the name of the song waits for a while after the
     mouse let it go */
  int songScrollPause;

  /* the moment of the last scroll of the name of the song */
  unsigned long songScrollTime;

  /* the buttons that are pressed */
  int pressedButton;
  bool pressedShuffle;
  bool pressedRepeat;
  bool pressedEq;
  bool pressedPl;
  bool pressedEject;

  /* the font of the skin */
  bool classicFont;
  SkinColor fontBackground;
  SkinColor fontForeground;

  /* the colours of the visualiser of the skin */
  SkinColor visColors[SKIN_VIS_COLORS];

  /*
    The state of the analyser: the height of every bar and the mark that
    shows the top of it, the same way the client of windows keeps them.
  */
  int analyserHeight[SPECTRUM_BANDS];
  int analyserPeak[SPECTRUM_BANDS];
  float analyserPeakSpeed[SPECTRUM_BANDS];

  bool loaded;
};

#endif
