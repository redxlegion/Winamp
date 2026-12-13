/*
  A window of the player that the skin draws.

  The window is created by the api layer of the player, which puts an
  AppKit window on the screen.  The drawing goes into a buffer of its own,
  and the buffer is put on the display when the window paints.
*/

#include <bfc/wasabi_std_wnd.h>
#include <api/wnd/api_window.h>

/*
  AppKit drags in the Carbon scheduler header, which typedefs ThreadID.
  The api layer has a class of the same name, so the Carbon one is
  renamed while the AppKit headers are read.
*/
#define ThreadID CarbonThreadID
#import <AppKit/AppKit.h>
#undef ThreadID

/*
  Foundation defines MIN/MAX/ABS as macros; the bfc headers define
  function templates with the same names.  The bfc headers have been
  parsed already, so the macros can be dropped safely.
*/
#undef MIN
#undef MAX
#undef ABS

#include "skin_panel_window.h"
#include "skin_cursor.h"
#include "skin_menu.h"

#include <bfc/wasabi_std.h>

/* the buttons that are held down */

SkinPanelWindow *SkinPanelWindow::activeWindow = nullptr;

SkinPanelWindow::SkinPanelWindow()
  : hwnd(0),
    buffer(0),
    presentationBuffer(0),
    doubleSize(false),
    width(0),
    height(0),
    id(L"panel"),
    active(false),
    dimTitleBar(true),
    draggingWindow(false),
    dragMouseX(0),
    dragMouseY(0),
    dragWindowX(0),
    dragWindowY(0),
    onSnap(nullptr),
    snapContext(nullptr),
    onSizeChanged(nullptr),
    sizeChangedContext(nullptr),
    cursors(true),
    mouseDown(false),
    menuOpened(false)
{
}

SkinPanelWindow::~SkinPanelWindow()
{
  if (buffer)
    SkinDeleteDC(buffer);

  if (presentationBuffer)
    SkinDeleteDC(presentationBuffer);

  if (hwnd)
  {
    Wasabi::Std::Wnd::destroyWnd(hwnd);
    hwnd = 0;
  }

  if (activeWindow == this)
    activeWindow = nullptr;
}

bool SkinPanelWindow::create(int windowWidth, int windowHeight, const wchar_t *name, bool acceptDrops)
{
  width = windowWidth;
  height = windowHeight;
  id = name;

  RECT rect;
  rect.left = 120;
  rect.top = 120;
  rect.right = 120 + getWidth();
  rect.bottom = 120 + getHeight();

  hwnd = Wasabi::Std::Wnd::createWnd(&rect, 1, acceptDrops ? 1 : 0, 0, 0, this);
  if (!hwnd)
    return false;

  Wasabi::Std::Wnd::setWndName(hwnd, name);

  /* the buffer the window is drawn into */
  buffer = SkinCreateDCForContext(nullptr, width, height);
  if (!buffer)
    return false;

  return true;
}

void SkinPanelWindow::setVisible(bool show)
{
  if (!hwnd)
    return;

  if (show)
  {
    Wasabi::Std::Wnd::showWnd(hwnd);
    refresh();
  }
  else
  {
    Wasabi::Std::Wnd::hideWnd(hwnd);
  }

  visible = show;
}

void SkinPanelWindow::setPosition(int x, int y)
{
  if (!hwnd)
    return;

  Wasabi::Std::Wnd::setWndPos(hwnd, nullptr, x, y, getWidth(), getHeight(),
                              1 /* no z order */, 1 /* no activate */,
                              0, 0 /* move */, 1 /* no resize */);
}

/*
  The place of the window on the screen.  The player keeps it between the
  runs, so that the window comes back where it was left.
*/
void SkinPanelWindow::getPosition(int *x, int *y)
{
  if (!hwnd)
    return;

  RECT window;
  Wasabi::Std::Wnd::getWindowRect(hwnd, &window);

  if (x) *x = window.left;
  if (y) *y = window.top;
}

void SkinPanelWindow::setSize(int newWidth, int newHeight)
{
  if (newWidth < 1 || newHeight < 1)
    return;

  bool changed = (newWidth != width || newHeight != height);

  width = newWidth;
  height = newHeight;

  if (!hwnd)
    return;

  /*
    The buffer the window is drawn into is made again, so that the parts
    of the window that are new are drawn into it.
  */
  if (changed && buffer)
  {
    SkinDeleteDC(buffer);
    buffer = SkinCreateDCForContext(nullptr, width, height);
  }

  RECT window;
  Wasabi::Std::Wnd::getWindowRect(hwnd, &window);

  Wasabi::Std::Wnd::setWndPos(hwnd, nullptr, window.left, window.top,
                             getWidth(), getHeight(),
                             1 /* no z order */, 1 /* no activate */,
                             0, 0 /* move */, 0 /* resize */);

  refresh();
}

/*
  The window is made twice the size.
*/
void SkinPanelWindow::setDoubleSize(bool doubleSize)
{
  if (this->doubleSize == doubleSize)
    return;

  int oldHeight = getHeight();

  this->doubleSize = doubleSize;

  if (presentationBuffer)
  {
    SkinDeleteDC(presentationBuffer);
    presentationBuffer = 0;
  }

  if (doubleSize)
  {
    presentationBuffer = SkinCreateDCForContext(nullptr, width * 2, height * 2);
  }

  if (hwnd)
  {
    RECT window;
    Wasabi::Std::Wnd::getWindowRect(hwnd, &window);

    /*
      The windows of the player that are put against the bottom of this
      one are put against it again, for it is another size now.  It is
      told before the window is made another size, for the windows that
      are put against it were put against the place it had before.
    */
    if (onSizeChanged)
      onSizeChanged(sizeChangedContext, hwnd, getHeight() - oldHeight);

    Wasabi::Std::Wnd::setWndPos(hwnd, nullptr, window.left, window.top,
                               getWidth(), getHeight(),
                               1 /* no z order */, 1 /* no activate */,
                               0, 0 /* move */, 0 /* resize */);
  }

  refresh();
}

void SkinPanelWindow::refresh()
{
  if (hwnd)
    Wasabi::Std::Wnd::invalidateRect(hwnd, nullptr);
}

/*
  The window is always in front of the other windows.
*/
void SkinPanelWindow::setAlwaysOnTop(bool onTop)
{
  if (!hwnd)
    return;

  NSWindow *window = (__bridge NSWindow *)hwnd;
  [window setLevel:onTop ? NSFloatingWindowLevel : NSNormalWindowLevel];
}

/*
  A menu of the window opens where the mouse is.
*/
void SkinPanelWindow::openMenu(NSMenu *menu, int x, int y)
{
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

void SkinPanelWindow::render(SkinDCHandle dc)
{
  if (!dc)
    return;

  paint(dc);
}

/*
  Takes a picture of the window that is on the screen.  The window is
  asked to paint itself into an offscreen context, so this shows what the
  window server puts on the display.
*/
bool SkinPanelWindow::snapshot(const char *path)
{
  NSWindow *window = (__bridge NSWindow *)hwnd;
  NSView *view = window.contentView;
  if (!view)
    return false;

  NSRect bounds = view.bounds;
  if (bounds.size.width <= 0 || bounds.size.height <= 0)
    return false;

  NSBitmapImageRep *rep = [view bitmapImageRepForCachingDisplayInRect:bounds];
  if (!rep)
    return false;

  [view cacheDisplayInRect:bounds toBitmapImageRep:rep];

  CGImageRef image = [rep CGImage];
  if (!image)
    return false;
  /* the picture belongs to the rep, so it is kept here while it is used */
  CGImageRetain(image);

  CFStringRef pathString = CFStringCreateWithCString(NULL, path, kCFStringEncodingUTF8);
  CFURLRef url = CFURLCreateWithFileSystemPath(NULL, pathString, kCFURLPOSIXPathStyle, false);
  CFRelease(pathString);
  if (!url)
  {
    CGImageRelease(image);
    return false;
  }

  CGImageDestinationRef destination = CGImageDestinationCreateWithURL(url, CFSTR("public.png"), 1, NULL);
  CFRelease(url);
  if (!destination)
  {
    CGImageRelease(image);
    return false;
  }

  CGImageDestinationAddImage(destination, image, NULL);
  bool ok = CGImageDestinationFinalize(destination) != 0;

  CFRelease(destination);
  CGImageRelease(image);
  return ok;
}

LRESULT SkinPanelWindow::wndProc(HWND hWnd, UINT uMsg, WPARAM wParam, LPARAM lParam)
{
  switch (uMsg)
  {
    case WM_DROPFILES:
    {
      /*
        The files that were dropped on the window are handed to the
        window.  The place
        of the drop is given, so that the window can put the files in
        the place of it.
      */
      HDROP drop = reinterpret_cast<HDROP>(wParam);

      POINT point = {0, 0};
      Wasabi::Std::Wnd::getDropPoint(drop, &point);

      int count = Wasabi::Std::Wnd::getDroppedFileCount(drop);

      std::vector<std::wstring> names;
      for (int i = 0; i < count; i++)
      {
        wchar_t buffer[1024];
        if (Wasabi::Std::Wnd::getDroppedFile(drop, i, buffer, 1024) <= 0)
          continue;

        names.push_back(buffer);
      }

      int x = point.x;
      int y = point.y;

      if (doubleSize)
      {
        x /= 2;
        y /= 2;
      }

      filesDropped(names, x, y);

      Wasabi::Std::Wnd::freeDroppedFiles(drop);
      break;
    }

    case WM_PAINT:
    {
      /* the drawing context of the window server is handed over */
      CGContextRef context = (CGContextRef)wParam;
      if (!context || !buffer)
        break;

      /* the window is drawn into the buffer of the window */
      paint(buffer);

      /*
        and the drawing is put on the display, twice the size when the
        window is twice the size
      */
      if (doubleSize && presentationBuffer)
      {
        SkinStretchBlt(presentationBuffer, 0, 0, width * 2, height * 2,
                       buffer, 0, 0, width, height, SRCCOPY);
        SkinPresent(presentationBuffer, context);
      }
      else
      {
        SkinPresent(buffer, context);
      }
      break;
    }

    case WM_LBUTTONDOWN:
    {
      int x = (int)(lParam & 0xFFFF);
      int y = (int)((lParam >> 16) & 0xFFFF);

      if (doubleSize)
      {
        x /= 2;
        y /= 2;
      }

      /* the window that was used the last is the one in front */
      activeWindow = this;
      active = true;

      if (y < getTitleHeight() && !isTitleBarButton(x, y))
      {
        /* the title bar drags the window */
        draggingWindow = true;

        POINT mouse;
        Wasabi::Std::getMousePos(&mouse);
        dragMouseX = mouse.x;
        dragMouseY = mouse.y;

        RECT window;
        Wasabi::Std::Wnd::getWindowRect(hWnd, &window);
        dragWindowX = window.left;
        dragWindowY = window.top;
        break;
      }

      mouseDown = true;
      mouseEvent(x, y, 1, (int)(wParam & (MK_LBUTTON | MK_RBUTTON | MK_SHIFT | MK_CONTROL | MK_ALT)));
      refresh();
      break;
    }

    case WM_LBUTTONDBLCLK:
    {
      int x = (int)(lParam & 0xFFFF);
      int y = (int)((lParam >> 16) & 0xFFFF);

      if (doubleSize)
      {
        x /= 2;
        y /= 2;
      }

      doubleClick(x, y, (int)(wParam & (MK_LBUTTON | MK_RBUTTON | MK_SHIFT | MK_CONTROL | MK_ALT)));
      break;
    }

    case WM_SETCURSOR:
    {
      /*
        The system is asking for the shape of the pointer of the mouse
        over the window.  The place of the mouse is the one that is
        given, so that the shape of the pointer is the one of the thing
        that is under it.
      */
      int x = (int)(lParam & 0xFFFF);
      int y = (int)((lParam >> 16) & 0xFFFF);

      if (doubleSize)
      {
        x /= 2;
        y /= 2;
      }

      if (cursors)
        SkinCursorSet(hWnd, cursorSlot(x, y));
      else
        Wasabi::Std::Wnd::setSystemCursor((OSWINDOWHANDLE)hWnd, IDC_ARROW);

      return TRUE;
    }

    case WM_MOUSEMOVE:
    {
      int x = (int)(lParam & 0xFFFF);
      int y = (int)((lParam >> 16) & 0xFFFF);

      if (doubleSize)
      {
        x /= 2;
        y /= 2;
      }

      if (draggingWindow)
      {
        /* the window follows the mouse */
        POINT mouse;
        Wasabi::Std::getMousePos(&mouse);

        RECT window;
        Wasabi::Std::Wnd::getWindowRect(hWnd, &window);

        int x2 = dragWindowX + (mouse.x - dragMouseX);
        int y2 = dragWindowY + (mouse.y - dragMouseY);

        /*
          The window is put against the other windows of the player, the
          same way the client of windows puts it there.
        */
        if (onSnap)
        {
          int w = window.right - window.left;
          int h = window.bottom - window.top;
          bool shift = (wParam & MK_SHIFT) != 0;

          onSnap(snapContext, hWnd, &x2, &y2, w, h, shift);
        }

        Wasabi::Std::Wnd::setWndPos(hWnd, nullptr, x2, y2,
                                    window.right - window.left,
                                    window.bottom - window.top,
                                    1 /* no z order */, 1 /* no activate */,
                                    0, 0 /* move */, 1 /* no resize */);
        break;
      }

      mouseEvent(x, y, 0,
                 mouseDown ? (int)(wParam & (MK_LBUTTON | MK_RBUTTON | MK_SHIFT | MK_CONTROL | MK_ALT)) : 0);

      /*
        The tip of the thing that is under the mouse of the user is
        shown.
      */
      {
        const wchar_t *text = tooltipText(x, y);

        POINT mouse;
        Wasabi::Std::getMousePos(&mouse);

        tooltip.setText(text, mouse.x, mouse.y);
      }

      refresh();
      break;
    }

    case WM_MOUSELEAVE:
    {
      /* the tip of the thing under the mouse goes away with it */
      tooltip.clear();
      break;
    }

    case WM_LBUTTONUP:
    {
      int x = (int)(lParam & 0xFFFF);
      int y = (int)((lParam >> 16) & 0xFFFF);

      if (doubleSize)
      {
        x /= 2;
        y /= 2;
      }

      if (draggingWindow)
      {
        draggingWindow = false;
        break;
      }

      mouseDown = false;
      mouseEvent(x, y, -1, (int)(wParam & (MK_SHIFT | MK_CONTROL | MK_ALT)));
      refresh();
      break;
    }

    case WM_MOUSEWHEEL:
    {
      /* the wheel of the mouse goes down when it is signed with a minus */
      int delta = (int)(short)((wParam >> 16) & 0xFFFF);
      wheelEvent(delta);
      refresh();
      break;
    }

    case WM_KEYDOWN:
    {
      /*
        The keys that have no letter of them, the delete key among them,
        come with their own message.
      */
      int modifiers = (int)((lParam >> 16) & 0xFFFF);
      int flags = 0;

      if (modifiers & KEY_MOD_SHIFT)
        flags |= MK_SHIFT;
      if (modifiers & KEY_MOD_CONTROL)
        flags |= MK_CONTROL;
      if (modifiers & KEY_MOD_ALT)
        flags |= MK_ALT;

      keyDown((int)wParam, flags);
      break;
    }

    case WM_CHAR:
    {
      /* the keys that were held down when the key was pressed */
      int modifiers = (int)((lParam >> 16) & 0xFFFF);
      bool anyModifier = (modifiers & (KEY_MOD_CONTROL | KEY_MOD_ALT | KEY_MOD_SHIFT)) != 0;

      if (!anyModifier)
      {
        /*
          The letters belong to the player only while the player is in
          front and the window has the keyboard.  A player that takes the
          letters of the user while he is writing in another application
          is of no use to him.  The shortcuts that carry a modifier are
          left to the player whatever the focus of the window is.
        */
        NSWindow *window = (__bridge NSWindow *)hWnd;
        if (![NSApp isActive] || ![window isKeyWindow])
          return 0;
      }

      /*
        The letter of the key that was pressed, and the keys that were
        held down when it was pressed.
      */
      wchar_t letter = (wchar_t)wParam;

      if (letter >= L'a' && letter <= L'z')
        letter = (wchar_t)(letter - L'a' + L'A');

      int flags = 0;

      if (modifiers & KEY_MOD_SHIFT)
        flags |= MK_SHIFT;
      if (modifiers & KEY_MOD_CONTROL)
        flags |= MK_CONTROL;
      if (modifiers & KEY_MOD_ALT)
        flags |= MK_ALT;

      keyPressed(letter, flags);
      break;
    }

    case WM_RBUTTONDOWN:
    {
      /*
        The right button of the mouse opens the menu of the window, the
        same way the client of windows does it.
      */
      int x = (int)(lParam & 0xFFFF);
      int y = (int)((lParam >> 16) & 0xFFFF);

      if (doubleSize)
      {
        x /= 2;
        y /= 2;
      }

      /*
        The window chooses the thing that is under the mouse before the
        menu opens.
      */
      menuOpened = false;

      rightMouseDown(x, y, (int)(wParam & (MK_RBUTTON | MK_SHIFT | MK_CONTROL | MK_ALT)));

      /* the menu of the window opens when the window has not opened a
         menu of its own */
      if (!menuOpened)
        popupMenu(x, y);

      break;
    }
  	default:
  		break;
  }

  return 0;
}
