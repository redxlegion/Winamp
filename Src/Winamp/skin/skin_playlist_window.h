/*
  The window of the playlist of the player.

  This is the playlist of the classic client of winamp: the window is
  drawn out of the bitmap of the skin, the songs are written with a font
  and the mouse chooses them.
*/

#ifndef NULLSOFT_WINAMP_SKIN_PLAYLIST_WINDOW_H
#define NULLSOFT_WINAMP_SKIN_PLAYLIST_WINDOW_H

#include "skin_panel_window.h"
#include "skin.h"

#include "../playback/playlist.h"
#include "../playback/playback.h"

/* the menu of the window is made with the classes of the system */
#ifdef __OBJC__
@class NSMenu;
#else
class NSMenu;
#endif

/* the size of the window of the playlist */
#define PLAYLIST_WINDOW_WIDTH  275
#define PLAYLIST_WINDOW_HEIGHT 116

/* the size of the window of the playlist when it is rolled up */
#define PLAYLIST_SHADE_HEIGHT  14

/* the places of the pieces of the window */
#define PLAYLIST_TITLE_HEIGHT   20

/* the name of the songs is written a little below the title of the list */
#define PLAYLIST_LIST_TOP       (PLAYLIST_TITLE_HEIGHT + 2)
#define PLAYLIST_BOTTOM_HEIGHT  38
#define PLAYLIST_LIST_LEFT      12
#define PLAYLIST_LIST_RIGHT     20

class SkinPlaylistWindow : public SkinPanelWindow
{
public:
  SkinPlaylistWindow();
  virtual ~SkinPlaylistWindow();

  /* loads the bitmap of the playlist out of the skin */
  bool load(const wchar_t *directory, const wchar_t *builtinDirectory);

  /*
    The bitmap of the playlist is read out of the skin again, for the
    skin of the player has been changed.
  */
  bool reload(const wchar_t *directory, const wchar_t *builtinDirectory);

  /* the bitmap of the playlist and the font of the songs are let go */
  void unload();

  /* the list of the songs and the engine that plays them */
  void setPlaylist(Playlist *playlist) { this->playlist = playlist; }
  void setPlayback(Playback *playback) { this->playback = playback; }

  /*
    The window of the player draws the skin, and the font of the skin is
    used for the times of the list, the same way the client of windows
    does it.
  */
  void setRenderer(SkinRenderer *renderer)
  {
    this->renderer = renderer;

    /* the font of the songs is made with the settings that are in use */
    applySettings();
  }

  /* the window is closed by the button of its title bar */
  void setOnClose(void (*onClose)(void *), void *context)
  {
    this->onClose = onClose;
    this->closeContext = context;
  }

  /*
    The files are put in the list, the same way the client of windows
    does it when the key of the keyboard is pressed.
  */
  void setOnAddFiles(void (*onAddFiles)(void *), void *context)
  {
    this->onAddFiles = onAddFiles;
    this->addFilesContext = context;
  }

  void setOnAddFolder(void (*onAddFolder)(void *), void *context)
  {
    this->onAddFolder = onAddFolder;
    this->addFolderContext = context;
  }

  /* the locations that are put in the list are told to the window */
  void setOnAddURL(void (*onAddURL)(void *), void *context)
  {
    this->onAddURL = onAddURL;
    this->addURLContext = context;
  }

  /* the list of the songs of the player */
  Playlist *getPlaylist() { return playlist; }

  /* the list of the songs is changed by the menu of it */
  void removeSelected();
  void selectAll();
  void selectNone();
  void invertSelection();
  void clear();
  void cropSelected();
  void removeMissing();

  /* the songs that are in the list more than once are taken out of it */
  void removeDuplicates();

  /* the songs that are chosen are moved up or down in the list */
  void moveSelectedUp();
  void moveSelectedDown();

  /* the names of the songs of the list are made bigger or smaller */
  void biggerFont();
  void smallerFont();
  void resetFont();

  void sort(int what);
  void reverse();
  void shuffle();

  /*
    The songs of the list are taken out of the disk, the same way the
    client of windows takes them out.
  */
  void removeFilesFromDisk();

  /*
    The names of the songs of the list are read out of their files again,
    the same way the client of windows reads them again.
  */
  void rebuildTitles();

  /* the names of all the songs of the list are read out of their files */
  void rebuildAllTitles();

  /* the names of a song are kept in the list, for the list can be put
     in order by them */
  void setNamesOfSong(int index, const wchar_t *file);

  /*
    The rate that is given to the songs of the list is written into their
    files, the same way the client of windows writes it.
  */
  void rateSelected(int rating);

  /*
    The list of the songs is written as a page of the system, the same
    way the client of windows writes it.
  */
  bool saveAsHtml(const wchar_t *path);

  /*
    The file of a song of the list is changed, and the name of the song
    comes out of the new file, the same way the client of windows does
    it when the name of a song of the list is changed.
  */
  void setEntryFile(int index, const wchar_t *file, const wchar_t *title, int length);

  /*
    The window rolls up into a bar, or it comes back from the bar, the
    same way the client of windows does it.
  */
  void toggleShade();
  bool isShaded() const { return shaded; }

  /*
    The buttons of the bottom of the window work with a single click,
    the same way the old client of windows worked them.  By default the
    stack of the things that a button can do opens when the mouse is
    pressed and closes when the thing is done.
  */
  void setOldSchoolButtons(bool enabled) { oldSchoolButtons = enabled; }
  bool isOldSchoolButtons() const { return oldSchoolButtons; }

  /*
    The window of the list of the songs is made another size freely,
    and not in the steps of the pieces of the skin, the same way the
    client of windows does it when the option of it is on.
  */
  void setFreeSize(bool free) { freeSize = free; }
  bool isFreeSize() const { return freeSize; }

  /*
    The list of the songs is written in a file and read from one.  The
    kind of the file comes from its name: m3u or pls.
  */
  bool saveToFile(const wchar_t *path);
  bool loadFromFile(const wchar_t *path);

  /* draws the window again, the list of the songs has changed */
  void songsChanged();

  /* the song whose name has the text of it in it is looked for */
  int findSong(const wchar_t *text);

  /* a song is shown in the list of the songs */
  void showSong(int index);
  void scrollToSong(int index);

  /* the song that plays is shown in the list of the songs */
  void showPlayingSong();

  /* the place of the top of a song in the list of the songs */
  int songTop(int index) const;

  /* the place of the list of the songs that the window shows */
  int getOffset() const { return listOffset; }
  void setOffset(int offset);

  /*
    The actions of the list that the window of the system does are told
    to the object that has the window of it, the same way the client of
    windows tells them to the client of windows.
  */
  enum Action
  {
    ACTION_ADD_URL = 0,
    ACTION_OPEN_URL,
    ACTION_EDIT_ENTRY,
    ACTION_JUMP_TO_FILE,
    ACTION_REFRESH_SKIN,
    ACTION_SEARCH,
    ACTION_OPEN_PLAYLIST,
    ACTION_SAVE_PLAYLIST,
    ACTION_TIME_DISPLAY,
    ACTION_BOOKMARK,
    ACTION_FILE_INFO,
    ACTION_GENERATE_HTML,
    ACTION_ALWAYS_ON_TOP,
    ACTION_EXPLORE_FOLDER,
    ACTION_SKIN_BROWSER,
    ACTION_REBUILD_TITLES
  };

  void setOnAction(void (*onAction)(void *, int), void *context)
  {
    this->onAction = onAction;
    this->actionContext = context;
  }

  /* the action of the list is done */
  void doAction(int action);

  /*
    The buttons at the bottom of the window open a stack of the things
    they can do, the same way the client of windows opens them.  The
    button that is pressed is the one at the bottom of the stack, and the
    others are above it.
  */
  enum Button
  {
    BUTTON_NONE = 0,
    BUTTON_ADD,
    BUTTON_REMOVE,
    BUTTON_SELECT,
    BUTTON_MISC,
    BUTTON_LIST
  };

  /* the stack of the button is closed */
  void closeFlyout();

  /*
    The button whose stack is open, and the thing of the stack that the
    mouse is on.  They are told for the stack to be seen.
  */
  int getFlyoutButton() const { return flyoutButton; }
  int getFlyoutOption() const { return flyoutOption; }

  /*
    The settings of the way the list is written are taken and put into
    the font of the songs.
  */
  void applySettings();

protected:
  void paint(SkinDCHandle dc);
  void mouseEvent(int x, int y, int type, int flags);

  /* the tip of the thing that is under the mouse of the user */
  const wchar_t *tooltipText(int x, int y);

  /* the pointer of the mouse over the thing of the window */
  int cursorSlot(int x, int y);
  void doubleClick(int x, int y, int flags);
  void rightMouseDown(int x, int y, int flags);
  void keyPressed(wchar_t key, int flags);
  void keyDown(int key, int flags);
  void wheelEvent(int delta);
  void popupMenu(int x, int y);
  void filesDropped(const std::vector<std::wstring> &names, int x, int y);
  int getTitleHeight() { return PLAYLIST_TITLE_HEIGHT; }

  /* the buttons of the title bar of the window */
  bool isTitleBarButton(int x, int y)
  {
    return y >= 3 && y <= 12 && x >= width - 30 && x <= width - 2;
  }

private:
  /* the drawing of the pieces of the window */
  void drawTitleBar(SkinDCHandle dc);
  void drawShadeBar(SkinDCHandle dc);
  void drawBarText(SkinDCHandle dc, const wchar_t *text);
  void drawList(SkinDCHandle dc);
  void drawBottom(SkinDCHandle dc);
  void drawScrollBar(SkinDCHandle dc);
  void drawTimes(SkinDCHandle dc);
  void drawMiniAnalyser(SkinDCHandle dc);

  /* the stack of the things that a button of the bottom can do */
  void drawFlyout(SkinDCHandle dc);

  /* the button of the bottom that the mouse is on */
  int buttonAt(int x, int y) const;

  /* the thing of the stack of the button that the mouse is on */
  int optionAt(int x, int y) const;

  /* the thing of the stack of the button is done */
  void doOption(int button, int option);

  /* the number of the things that the button can do */
  static int buttonOptions(int button);

  /* the song that the mouse is on */
  int songAt(int x, int y) const;

  /* the songs of the list are made bigger or smaller */
  void setFontHeight(int height);

  /* the names of the songs are written from the right to the left */
  bool isRightToLeft() const;

  /*
    The song that the mouse is on is chosen when the right button of the
    mouse is pressed on it, the same way the client of windows chooses
    it.
  */
  void selectAt(int x, int y, bool withControl);

  /* the place of the list that the window shows */
  void scrollTo(int y);

  /* the number of the songs that the window shows */
  int visibleSongs() const;

  /* the number of the songs that the window shows when it is not rolled up */
  int rowsOfTheWindow() const;

  /* the place of the list that the window shows */
  int listOffset;

  /* the bitmap of the playlist */
  SkinBitmapHandle plBitmap;

  /* the context the bitmap of the playlist is put into */
  SkinDCHandle source;

  /* the list of the songs and the engine that plays them */
  Playlist *playlist;
  Playback *playback;

  /* the drawing of the skin, for the font of it */
  SkinRenderer *renderer;

  /* the colours and the font of the list */
  SkinColor colorNormal;
  SkinColor colorCurrent;
  SkinColor colorBackground;
  SkinColor colorSelected;
  wchar_t fontName[64];
  SkinFontHandle font;
  int fontHeight;

  /* the thing that is pressed */
  bool pressedClose;

  /* the window is rolled up into a bar */
  bool shaded;

  /* the height that the window has when it is not rolled up */
  int unrolledHeight;

  /* the button of the bar that rolls the window up is pressed */
  bool pressedShade;

  /* the scroll bar of the list */
  bool draggingScrollBar;

  /* the stack of the things that a button of the bottom can do */
  int flyoutButton;
  int flyoutOption;

  /* the buttons of the bottom work with a single click */
  bool oldSchoolButtons;

  /* the window is made another size freely */
  bool freeSize;

  /* the grip at the corner makes the window another size */
  bool resizing;
  int resizeX;
  int resizeY;
  int resizeWidth;
  int resizeHeight;

  /* the place and the time of the last press of the mouse, to know
     whether the songs are chosen twice */
  int lastClickX;
  int lastClickY;
  unsigned long lastClickTime;

  /* a song is taken with the mouse to another place of the list */
  bool draggingSong;
  int draggingIndex;
  int draggingTo;
  int draggingOffset;

  /* the song that was chosen first, for the selection that is made
     with the shift key */
  int anchorIndex;

  /* the selection was made with the shift key */
  bool shiftSelection;

  /* the actions of the list are told to the object that has the window */
  void (*onAction)(void *, int);
  void *actionContext;

  /* the window is closed */
  void (*onClose)(void *);
  void *closeContext;

  /* the files are put in the list */
  void (*onAddFiles)(void *);
  void *addFilesContext;
  void (*onAddFolder)(void *);
  void *addFolderContext;

  void (*onAddURL)(void *);
  void *addURLContext;

  /* the songs are put in the list */
};

#endif
