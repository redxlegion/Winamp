/*
  The window of the player with the classic skin.

  This is the window of the desktop client of winamp: it is drawn by the
  skin renderer, and the mouse is given to it, so that the controls of
  the skin work.
*/

#ifndef NULLSOFT_WINAMP_SKIN_WINDOW_H
#define NULLSOFT_WINAMP_SKIN_WINDOW_H

#include <bfc/wasabi_std_wnd.h>
#include <api/wnd/api_window.h>

#include <string>
#include <vector>

#include "../skin/skin.h"
#include "../skin/skin_tooltip.h"
#include "../skin/skin_equalizer_window.h"
#include "../skin/skin_playlist_window.h"
#include "../playback/playback.h"
#include "../playback/bookmarks.h"

/*
  The windows of the foundation of macOS are the windows of the player,
  and they are given back, so that a picture of them can be made.
*/
@class NSWindow;

/*
  The window of the player.  It is a window of the api layer of the
  player, so that the messages of the window come the same way as they do
  on windows.
*/
class SkinWindow : public ifc_window
{
public:
  SkinWindow();
  virtual ~SkinWindow();

  /* creates the window and loads the skin */
  bool create(const wchar_t *skinDirectory, const wchar_t *builtinDirectory);

  /*
    Another skin is loaded, the same way the client of windows loads it
    when another skin is chosen: the window is drawn with the new skin
    and the shape of it is made again.
  */
  bool loadSkin(const wchar_t *skinDirectory);

  /* the skin of the player is read again, the same way the client of
     windows reads it again when the key of it is pressed */
  bool reloadSkin();

  /* the window is hidden and shown again, the same way the client of
     windows hides it when the close button is pressed with the shift key
     held down */
  void setHidden(bool hidden);
  bool isHidden() const { return hidden; }

  /* the directory of the skin that the window shows */
  const wchar_t *getSkinDirectory() const { return skinDirectory; }

  /* the path the skin was taken from: the file of the archive when it
     comes as one, and the directory of the skin otherwise */
  const wchar_t *getSkinSource() const { return skinSource; }

  /* the directory of the skin that is built into the player */
  const wchar_t *getBuiltinDirectory() const { return builtinDirectory; }

  /* the skin that the window shows */
  SkinRenderer *getSkin() { return &skin; }

  /*
    The skin of the player is another one when the switch of the random
    skin is on, the same way the client of windows does it when a song
    begins.
  */
  void setRandomSkin(bool on) { randomSkin = on; }

  /* the window of the equalizer is twice the size when the main window
     is twice the size */
  void setEqualizerDoubleSize(bool on) { eqdsize = on; }
  bool isEqualizerDoubleSize() const { return eqdsize; }

  /* the buttons of the bottom of the playlist work with a single click */
  void setOldSchoolPlaylistButtons(bool on) { oldSchoolPlaylistButtons = on; }
  bool isOldSchoolPlaylistButtons() const { return oldSchoolPlaylistButtons; }

  /*
    The place and the size of the window of the list of the songs are
    the ones they were when the player was closed, the same way the
    client of windows puts them there.
  */
  void setSavedPlaylistState(int x, int y, int width, int height, bool shaded, bool open)
  {
    savedPlaylistX = x;
    savedPlaylistY = y;
    savedPlaylistWidth = width;
    savedPlaylistHeight = height;
    savedPlaylistShaded = shaded;
    savedPlaylistOpen = open;
  }

  /* the window of the list of the songs is opened when the saved state
     of it is that it was open */
  bool shouldOpenPlaylist() const { return savedPlaylistOpen; }
  void clearSavedPlaylistState() { savedPlaylistOpen = false; }

  /* the place, the size and the state of the window of the equalizer
     are the ones they were when the player was closed */
  void setSavedEqualizerState(int x, int y, int width, int height, bool shaded, bool open)
  {
    savedEqualizerX = x;
    savedEqualizerY = y;
    savedEqualizerWidth = width;
    savedEqualizerHeight = height;
    savedEqualizerShaded = shaded;
    savedEqualizerOpen = open;
  }

  /* the window of the equalizer is opened when the saved state of it is
     that it was open */
  bool shouldOpenEqualizer() const { return savedEqualizerOpen; }
  void clearSavedEqualizerState() { savedEqualizerOpen = false; }

  /* the directory of the skins that are installed */
  void setSkinsDirectory(const wchar_t *directory);

  /*
    The bookmarks of the player.  The songs that are kept for later are
    in them, the same way the client of windows keeps them.
  */
  void setBookmarks(Bookmarks *bookmarks) { this->bookmarks = bookmarks; }

  /* the bookmarks that are in the file */
  std::vector<Bookmark> getBookmarks() const;

  /*
    Another skin is taken out of the directory of the skins, the same way
    the client of windows takes one when a song begins.
  */
  void randomSkinPlayed();

  /*
    The engine that plays the songs.  The window gives the songs that are
    dropped on it to it, and the buttons of the skin drive it.
  */
  void setPlayback(Playback *playback);
  Playback *getPlayback() { return playback; }

  /*
    The files that were dropped on the window of the player go into the
    list of the songs.  The keys of the modifiers that were held down at
    the drop are given, the same way the client of windows knows them
    with the state of the keys.
  */
  void handleDroppedFiles(const std::vector<std::wstring> &names, int flags);

  /*
    The plugin of the visualiser that draws the sound of the song in a
    window of its own.  An empty name means that the analyser of the
    player is used, the same way the client of windows does it.
  */
  void setVisPlugin(const wchar_t *name);
  const wchar_t *getVisPlugin() const;

  /*
    The plugin of the visualiser is let go of and taken up again, the
    same way the client of windows does it with the switch of it.
  */
  void toggleVisPlugin();

  /*
    The plugin of the visualiser is told to show its own window of
    settings, the same way the client of windows tells it.
  */
  void configureVisPlugin();

  /*
    The bar of the title of the windows is dimmed when they are not in
    front, the same way the client of windows dims it when the option of
    it is on.
  */
  void setDimTitleBar(bool dim);

  /*
    The window of the player is not in front of the other windows when
    the player is in the background, the same way the client of windows
    takes it out of the way when a full screen application is in front.
  */
  void setDroppedInBackground(bool dropped);

  /* the place of the window in front of the other windows */
  void updateWindowLevel();

  /* the name of the window, which says what the player is playing */
  const std::wstring &getCaption() const { return caption; }

  /* the window procedure of the player */
  virtual LRESULT wndProc(HWND hWnd, UINT uMsg, WPARAM wParam, LPARAM lParam);

  /*
    Puts the state of the player into the skin and draws the window
    again.  The player calls it while the song is playing.
  */
  void refresh();

  /*
    The window is drawn again and the name of the song scrolls a little,
    the same way the client of windows does it.
  */
  void tick();

  /*
    The analyser of the window is drawn again.  The sound is taken apart
    here, in the thread that draws the window, the same way the client
    of windows takes it apart in the thread of the analyser.
  */
  void updateSpectrum();

  /*
    The right button of the mouse opens a menu on the window of the
    player.  Every part of the window has a menu of its own, the same
    way the client of windows has one for every part of it.
  */
  void showRightMenu(int x, int y);

  /* the menu that belongs to the place of the window that the mouse is on */
  NSMenu *rightMenuAt(int x, int y);

  /*
    The way the analyser shows the sound: nothing at all, the bands of
    the spectrum, or the shape of the sound.
  */
  void setAnalyserMode(int mode);

  /*
    The name of the song says where the song goes while the bar of the
    place in the song is dragged.
  */
  void showSeekTarget();

  virtual int _dispatch(int msg, void *retval, void **params = 0, int nparam = 0) { return 0; }
  virtual OSWINDOWHANDLE getOsWindowHandle() { return hwnd; }
  virtual OSMODULEHANDLE getOsModuleHandle() { return 0; }
  virtual int getPreferences(int what) { return 0; }
  virtual void setPreferences(int what, int v) { }
  virtual ifc_window *rootWndFromPoint(POINT *pt) { return this; }
  virtual int rootwnd_paintTree(ifc_canvas *canvas, api_region *r) { return 0; }
  virtual ifc_window *getBaseTextureWindow() { return this; }
  virtual void rootwnd_renderBaseTexture(ifc_canvas *c, const RECT *r, int alpha) { }
  virtual int childNotify(ifc_window *child, int msg, intptr_t p1, intptr_t p2) { return 0; }
  virtual api_region *getRegion() { return 0; }
  virtual const wchar_t *getId() { return L"main"; }
  virtual const wchar_t *getRootWndName() { return L"Winamp"; }
  virtual TimerClient *getTimerClient() { return 0; }

  /* the window of the player */
  OSWINDOWHANDLE hwnd;

  /* takes a picture of the window that is on the screen */
  bool snapshot(const char *path);

  /* the windows of the equalizer and of the playlist */
  void openEqualizer();
  void closeEqualizer();
  void openPlaylist();
  void closePlaylist();

  bool isEqualizerOpen() const { return equalizerOpen; }
  bool isPlaylistOpen() const { return playlistOpen; }

  /* the windows of the equalizer and of the playlist */
  SkinEqualizerWindow *getEqualizerWindow() { return &equalizerWindow; }
  SkinPlaylistWindow *getPlaylistWindow() { return &playlistWindow; }

  /*
    The presets of the equalizer are kept in a file, the same way the
    client of windows keeps them.
  */
  void setEqualizerPresets(EqPresets *presets) { equalizerPresets = presets; }

  /*
    The songs of the player are chosen with a panel of the system.

    The files of the player take the place of the songs of the list and
    they play, the way the button of the files of the client of windows
    does it.  The files that are added to the list of the songs leave the
    songs that are in it alone, the way the menu of the list of the songs
    does it.
  */
  void openFiles();
  void addFilesToPlaylist();

  /*
    The list of the songs is written in a file and read from one, the
    same way the client of windows does it.
  */
  void openPlaylistFile();
  void savePlaylistFile();

  /*
    The songs of a folder are put in the list of the player.  The folder
    takes the place of the songs of the list, the way the button of the
    files of the client of windows does it with the shift key held down,
    or the songs of the list stay and the folder is added to them.
  */
  void openFolder();
  void addFolderToPlaylist();

  /*
    The actions of the player that the window of the system does are
    told to the object that has the window of it, the same way the client
    of windows tells them to the client of windows.
  */
  enum Action
  {
    ACTION_SKIN_BROWSER = 0,
    ACTION_PREFERENCES,
    ACTION_BOOKMARKS,
    ACTION_JUMP_TO_TIME,
    ACTION_JUMP_TO_FILE,
    ACTION_VIDEO,
    ACTION_ADD_URL,
    ACTION_OPEN_URL,
    ACTION_EDIT_ENTRY,
    ACTION_SEARCH,
    ACTION_REFRESH_SKIN,
    ACTION_OPEN_PLAYLIST,
    ACTION_SAVE_PLAYLIST,
    ACTION_ABOUT,
    ACTION_BOOKMARK_SONGS,
    ACTION_FILE_INFO,
    ACTION_GENERATE_HTML,
    ACTION_ALWAYS_ON_TOP,
    ACTION_EXPLORE_FOLDER,
    ACTION_REBUILD_TITLES
  };

  void setOnAction(void (*onAction)(void *, int), void *context)
  {
    this->onAction = onAction;
    this->actionContext = context;
  }

  /* the action of the player is done */
  void doAction(int action);

  /*
    The value of a band of the sound is shown in the window of the player,
    the same way the client of windows shows it there.
  */
  void setEqValue(const wchar_t *text);

  /*
    A window with the information of the song that plays opens, the same
    way the client of windows opens it.
  */
  NSWindow *showFileInfo();

  /*
    A button of the clutter bar does its work.  The clutter bar is the
    little row of buttons at the left of the window.
  */
  void clutterButton(int which);

  /* the window is rolled up into a bar, or it is made the size it was */
  void toggleShade();

  /* the menu of the player opens under the button of the menu */
  void showMenu(int x, int y);

  /* the place of the window on the screen */
  void getPosition(int *x, int *y);
  void setPosition(int x, int y);

  /*
    The window of the player is twice the size, the same way the client
    of windows makes it: the bitmaps of the skin are made twice as big.
  */
  void setDoubleSize(bool doubleSize);
  bool isDoubleSize() const { return skin.getState()->doubleSize != 0; }

  /*
    The time of the song is the time that is gone, or the time that is
    left, the same way the client of windows shows it.
  */
  void setTimeLeftMode(bool timeLeft);
  bool isTimeLeftMode() const { return skin.getState()->timeLeftMode != 0; }

  /* the window of the player is always in front of the other windows */
  void setAlwaysOnTop(bool alwaysOnTop);

  /* the sound of the player goes louder and quieter */
  void volumeUp();
  void volumeDown();

  /* the tips of the windows of the player are shown or not */
  void setTooltips(bool enabled);

  /* the pointers of the mouse change over the windows or not */
  void setCursors(bool enabled);
  bool isAlwaysOnTop() const { return alwaysOnTop; }

  /* the size of the window on the screen */
  int getWidth() const;
  int getHeight() const;

  /*
    The window that is moved is put against the other windows of the
    player, the same way the client of windows puts it there.  The place
    of the window is changed when it has to be put against another one.
  */
  void snapWindow(HWND moving, int *x, int *y, int width, int height, bool shift);

  /*
    The windows of the player that are put against the bottom of a
    window are put against it again when it moves or when it changes its
    size, the same way the client of windows does it.  A window that is
    rolled up into a bar is as high as a bar, so the windows that are
    put against it come closer to it.
  */
  void moveDockedWindows(HWND moved, const RECT &oldRect, int differenceX, int differenceY);

  /* the one that puts the windows against each other for the windows */
  static void snapRectToRect(RECT *source, const RECT &dest, int distance);

protected:
  /*
    Asks the user for the songs to play.  The panel of the system is
    shown, and the names of the songs that are chosen come back.
  */
  virtual bool askForFiles(std::vector<std::wstring> &names);

  /* the folder of the songs is asked for */
  virtual bool askForFolder(std::vector<std::wstring> &names);

  /* the place on the network of a song is asked for */
  virtual bool askForUrl(std::wstring &url);

public:
  /*
    The place on the network of a song is asked for.  The place takes the
    place of the songs of the list and it plays, the way the button of
    the files of the client of windows does it with the control key held
    down, or the songs of the list stay and the place is added to them.
  */
  void openUrl();
  void addUrlToPlaylist();

private:
  /* the songs are chosen, and the list is emptied first when they take
     the place of the songs that are in it */
  void chooseFiles(bool clearList, bool playFiles);
  void chooseFolder(bool clearList);
  void chooseUrl(bool clearList);

  /* the place of the mouse in the coordinates of the skin */
  void mousePosition(int lParam, int *x, int *y);

  /*
    The cursor of the pointer of the mouse over the place of the mouse,
    the same way the client of windows has one of them for every place
    of the window of the player.
  */
  int cursorSlot(int x, int y);

  /* the skin that the window shows */
  SkinRenderer skin;

  /* the engine that plays the songs */
  Playback *playback;

  /* the windows of the equalizer and of the playlist */
  /* the tip of the thing that is under the mouse of the user */
  SkinTooltip tooltip;

  SkinEqualizerWindow equalizerWindow;
  SkinPlaylistWindow playlistWindow;
  bool equalizerOpen;
  bool playlistOpen;

  /* the saved place and the size of the window of the list of the songs */
  int savedPlaylistX;
  int savedPlaylistY;
  int savedPlaylistWidth;
  int savedPlaylistHeight;
  bool savedPlaylistShaded;
  bool savedPlaylistOpen;

  /* the saved place and the size of the window of the equalizer */
  int savedEqualizerX;
  int savedEqualizerY;
  int savedEqualizerWidth;
  int savedEqualizerHeight;
  bool savedEqualizerShaded;
  bool savedEqualizerOpen;

  /* the presets of the equalizer */
  EqPresets *equalizerPresets;

  /* the directories of the skin */
  wchar_t skinDirectory[1024];
  wchar_t skinSource[1024];
  wchar_t builtinDirectory[1024];

  /* the windows of the player are put under the window of the player */
  void positionWindows();

  /* the shape of the window comes out of the region of the skin */
  void applyRegion();

  /*
    The name of the window says what the player is playing, the same
    way the client of windows writes it in the bar of the title of the
    window.
  */
  void updateCaption();

  /* the window of the player comes to the front */
  void bringToFront();

  /* the button of the transport that was put down */
  int pressedButton;

  /* the buffer the window is drawn into */
  SkinDCHandle buffer;

  /* where the window was when the mouse was put down on the title bar */
  bool draggingWindow;

  /* the mouse button is held down */
  bool mouseDown;
  int dragMouseX;
  int dragMouseY;
  int dragWindowX;
  int dragWindowY;

  /* the window of the player is always in front of the other windows */
  bool alwaysOnTop;

  /* the player is in the background, so the window is not in front */
  bool droppedInBackground;

  /* the skin of the player is another one when a song begins */
  bool randomSkin;

  /* the window of the equalizer is twice the size when the main window
     is twice the size */
  bool eqdsize;

  /* the buttons of the bottom of the playlist work with a single click */
  bool oldSchoolPlaylistButtons;

  /* the window is hidden */
  bool hidden;

  /* the directory of the skins that are installed */
  wchar_t skinsDirectory[1024];

  /* the name of the window that was said last, for it is not said again */
  std::wstring caption;

  /* the bookmarks of the player */
  Bookmarks *bookmarks;

  /* the last click on the name of the song, for the double click */

  /* the keys of the keyboard that are held down */
  int modifierFlags;

  /* the actions of the player are told to the object that has the window */
  void (*onAction)(void *, int);
  void *actionContext;
};

#endif
