/*
  A window of the player that the skin draws.

  The playlist and the equalizer are windows of their own, the same way
  they are in the client of windows: they are drawn out of the bitmaps of
  the skin, and the mouse is given to them, so that the things that can be
  done with the mouse work.

  The window is a window of the api layer of the player, so that the
  messages of the mouse come the same way as they do on windows.
*/

#ifndef NULLSOFT_WINAMP_SKIN_PANEL_WINDOW_H
#define NULLSOFT_WINAMP_SKIN_PANEL_WINDOW_H

#include <bfc/wasabi_std_wnd.h>
#include <api/wnd/api_window.h>

#include <string>
#include <vector>

#include "../platform/mac/win_gdi.h"
#include "skin_tooltip.h"

/* the menu of the window is made with the classes of the system */
#ifdef __OBJC__
@class NSMenu;
#else
class NSMenu;
#endif

class SkinPanelWindow : public ifc_window
{
public:
  SkinPanelWindow();
  virtual ~SkinPanelWindow();

  /* creates the window of the player */
  bool create(int width, int height, const wchar_t *name, bool acceptDrops = false);

  /* shows the window or hides it */
  void setVisible(bool visible);
  bool isVisible() const { return visible; }

  /* puts the window at a place of the screen */
  void setPosition(int x, int y);

  /* the place of the window on the screen */
  void getPosition(int *x, int *y);

  /* makes the window another size */
  void setSize(int width, int height);

  /* draws the window again */
  void refresh();

  /*
    The bar of the title of the window is dimmed when the window is not
    in front, the same way the client of windows dims it when the
    option of it is on.
  */
  void setDimTitleBar(bool dim) { dimTitleBar = dim; }

  /*
    Draws the window into a device context, the same way it is drawn on
    the screen.  It is used to see what the window looks like without a
    screen.
  */
  void render(SkinDCHandle dc);

  /* the window procedure of the player */
  virtual LRESULT wndProc(HWND hWnd, UINT uMsg, WPARAM wParam, LPARAM lParam);

  /* the window of the player */
  OSWINDOWHANDLE hwnd;

  /* the size of the window */
  int getWidth() const { return width * (doubleSize ? 2 : 1); }
  int getHeight() const { return height * (doubleSize ? 2 : 1); }

  /*
    The window is made twice the size, the same way the client of
    windows does it: the drawing is made in the size of the skin, and
    the drawing is put on the display twice the size.
  */
  void setDoubleSize(bool doubleSize);
  bool isDoubleSize() const { return doubleSize; }

  /* takes a picture of the window that is on the screen */
  bool snapshot(const char *path);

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
  virtual const wchar_t *getId() { return id; }
  virtual const wchar_t *getRootWndName() { return L"Winamp"; }
  virtual TimerClient *getTimerClient() { return 0; }

protected:
  /* the drawing of the window */
  virtual void paint(SkinDCHandle dc) = 0;

  /* the mouse of the window */
  virtual void mouseEvent(int x, int y, int type, int flags) = 0;

  /* the wheel of the mouse */
  virtual void wheelEvent(int delta) { }

  /* the menu of the window opens where the right button of the mouse is */
  virtual void popupMenu(int x, int y) { }

  /* a menu of the window opens where the mouse is */
  void openMenu(NSMenu *menu, int x, int y);

  /*
    The right button of the mouse is pressed on the window.  The window
    can choose the thing that is under the mouse before the menu opens,
    the same way the client of windows does it.
  */
  virtual void rightMouseDown(int x, int y, int flags) { }

  /*
    A double click on the window.  The windows that do something with it
    say so here.
  */
  virtual void doubleClick(int x, int y, int flags) { }

  /*
    A key of the keyboard was pressed on the window.  The window can do
    its work with it, the same way the client of windows does it.  The
    key is the letter of it and the flags say which of the other keys
    were held down.
  */
  virtual void keyPressed(wchar_t key, int flags) { }

  /*
    The files that were dropped on the window.  The names of them and
    the place of the drop are given, so that the window can put the
    files in the place of it, the same way the client of windows does it.
  */
  virtual void filesDropped(const std::vector<std::wstring> &names, int x, int y) { }

  /*
    A key of the keyboard that has no letter of it was pressed on the
    window, the same way the client of windows does it.  The key is the
    code of it.
  */
  virtual void keyDown(int key, int flags) { }

  /* the height of the title bar of the window, zero when it has none */
  virtual int getTitleHeight() { return 0; }

  /*
    The tip of the thing that is under the mouse of the user.  The name
    of it is the one of the client of windows.
  */
  virtual const wchar_t *tooltipText(int x, int y) { (void)x; (void)y; return nullptr; }

  /*
    The cursor of the pointer of the mouse over the thing of the window,
    the same way the client of windows has one of them for every place
    of the window of the player.
  */
  virtual int cursorSlot(int x, int y) { (void)x; (void)y; return -1; }

public:
  /* the tips of the windows of the player are shown or not */
  void setTooltips(bool enabled) { tooltip.setEnabled(enabled); }

  /* the pointers of the mouse change over the window or not */
  void setCursors(bool enabled) { cursors = enabled; }

  /* the window is always in front of the other windows */
  void setAlwaysOnTop(bool onTop);

protected:

  /*
    The window is put against the other windows of the player when it is
    moved, the same way the client of windows puts it there.  The one
    that is called is given the place of the window and the size of it,
    and it changes the place of it when the window has to be put against
    another one.
  */
public:
  void setOnSnap(void (*onSnap)(void *context, HWND moving, int *x, int *y, int width, int height, bool shift),
                 void *context)
  {
    this->onSnap = onSnap;
    this->snapContext = context;
  }

  /*
    The window says that its size has changed, so that the windows of
    the player that are put against it are put against it again.  The
    difference of the size is the one that the height of it has changed.
  */
  void setOnSizeChanged(void (*onSizeChanged)(void *context, HWND window, int difference),
                        void *context)
  {
    this->onSizeChanged = onSizeChanged;
    this->sizeChangedContext = context;
  }

protected:

  /*
    The window is asked if the place of the mouse is a button of its
    title bar, for the title bar of the window drags it when the button
    is not there.  The window that has buttons in its title bar says so
    here, the same way the client of windows asks it.
  */
  virtual bool isTitleBarButton(int x, int y) { return false; }

  /* the buffer the window is drawn into */
  SkinDCHandle buffer;

  /* the buffer the window is put on the display with, twice the size */
  SkinDCHandle presentationBuffer;

  /* the window is twice the size */
  bool doubleSize;

  /* the size of the window */
  int width;
  int height;

  /* the name of the window */
  const wchar_t *id;

  /* the window that was used the last, its title bar is the one that is
     drawn the way a window that is in front is drawn */
  static SkinPanelWindow *activeWindow;

  /* the window is in front */
  bool active;

  /*
    The bar of the title of the window is dimmed when the window is not
    in front, the same way the client of windows dims it when the
    option of it is on.
  */
  bool dimTitleBar;

  /* the window is on the screen */
  bool visible;

protected:
  /* the menu of the window has been opened by the right button */
  bool menuOpened;

  /* the one that is told that the size of the window has changed */
  void (*onSizeChanged)(void *context, HWND window, int difference);
  void *sizeChangedContext;

private:
  /* the place the mouse was put down on the title bar */
  bool draggingWindow;

  int dragMouseX;
  int dragMouseY;
  int dragWindowX;
  int dragWindowY;

  /* the mouse button is held down */
  bool mouseDown;

  /* the tip of the thing that is under the mouse of the user */
  SkinTooltip tooltip;

  /* the pointers of the mouse change over the window */
  bool cursors;

  /* the one that puts the window against the other windows */
  void (*onSnap)(void *context, HWND moving, int *x, int *y, int width, int height, bool shift);
  void *snapContext;

};

#endif
