/*
  Runtime test for the dropping of files on the window.

  The window of the player has to take the files that are dropped on it,
  the same way the window of the windows does it: the drop comes as the
  WM_DROPFILES message, with the names of the files in it.

  The test puts a file on the pasteboard and lets the view of the window
  do the drop, so the whole way of the files is checked.
*/

#include <bfc/std_math.h>

#define ThreadID CarbonThreadID
#import <AppKit/AppKit.h>
#undef ThreadID

#undef MAX
#undef MIN
#undef ABS

#include <precomp.h>
#include <api/wnd/api_window.h>
#include <bfc/wasabi_std_wnd.h>

#include <stdio.h>
#include <string.h>
#include <string>
#include <vector>

#include "mockdrag.h"

/* the files that the window procedure got */
static std::vector<std::wstring> g_dropped;
static int g_dropMessages = 0;

/* a window that remembers the files that were dropped on it */
class TestWindow : public ifc_window
{
public:
  LRESULT wndProc(HWND hWnd, UINT uMsg, WPARAM wParam, LPARAM lParam) override
  {
    if (uMsg == WM_DROPFILES)
    {
      g_dropMessages++;

      HDROP drop = reinterpret_cast<HDROP>(wParam);
      int count = Wasabi::Std::Wnd::getDroppedFileCount(drop);

      for (int i = 0; i < count; i++)
      {
        wchar_t buffer[1024];
        if (Wasabi::Std::Wnd::getDroppedFile(drop, i, buffer, 1024) <= 0)
          continue;

        g_dropped.push_back(buffer);
      }

      Wasabi::Std::Wnd::freeDroppedFiles(drop);
    }

    return 0;
  }

  int _dispatch(int msg, void *retval, void **params = 0, int nparam = 0) override { return 0; }
  virtual OSWINDOWHANDLE getOsWindowHandle() { return hwnd; }
  virtual OSMODULEHANDLE getOsModuleHandle() { return 0; }
  virtual int getPreferences(int what) { return 0; }
  virtual void setPreferences(int what, int v) { }
  virtual ifc_window *rootWndFromPoint(POINT *pt) { return 0; }
  virtual int rootwnd_paintTree(ifc_canvas *canvas, api_region *r) { return 0; }
  virtual ifc_window *getBaseTextureWindow() { return this; }
  virtual void rootwnd_renderBaseTexture(ifc_canvas *c, const RECT *r, int alpha) { }
  virtual int childNotify(ifc_window *child, int msg, intptr_t p1, intptr_t p2) { return 0; }
  virtual api_region *getRegion() { return 0; }
  virtual const wchar_t *getId() { return L"test"; }
  virtual const wchar_t *getRootWndName() { return L"test"; }
  virtual TimerClient *getTimerClient() { return 0; }

  OSWINDOWHANDLE hwnd;
};

int main()
{
  @autoreleasepool
  {
    NSApplication *app = [NSApplication sharedApplication];
    [app setActivationPolicy:NSApplicationActivationPolicyRegular];
    [app finishLaunching];

    TestWindow win;
    RECT r;
    r.left = 100;
    r.top = 100;
    r.right = 400;
    r.bottom = 300;

    /* the window takes the files that are dropped on it */
    win.hwnd = Wasabi::Std::Wnd::createWnd(&r, 1, 1, 0, 0, &win);
    if (!win.hwnd)
    {
      printf("FAIL: createWnd returned NULL\n");
      return 1;
    }

    NSWindow *nswin = (__bridge NSWindow *)win.hwnd;
    NSView *view = nswin.contentView;
    if (!view)
    {
      printf("FAIL: the window has no content view\n");
      return 1;
    }

    /* the view has to take the files that are dropped on it */
    if (![[view registeredDraggedTypes] count])
    {
      printf("FAIL: the window does not take the files that are dropped on it\n");
      return 1;
    }

    /* a file on the pasteboard */
    NSPasteboard *pasteboard = [NSPasteboard pasteboardWithUniqueName];
    [pasteboard clearContents];
    [pasteboard writeObjects:@[ [NSURL fileURLWithPath:@"/tmp/a-song.mp3"],
                                 [NSURL fileURLWithPath:@"/tmp/another-song.mp3"] ]];

    MockDrag *drag = [[MockDrag alloc] init];
    [drag setPasteboard:pasteboard];

    if (![view performDragOperation:drag])
    {
      printf("FAIL: the window does not take the drop\n");
      return 1;
    }

    if (g_dropMessages != 1)
    {
      printf("FAIL: the window procedure got %d drop messages\n", g_dropMessages);
      return 1;
    }

    if (g_dropped.size() != 2)
    {
      printf("FAIL: %d files came out of the drop\n", (int)g_dropped.size());
      return 1;
    }

    if (g_dropped[0] != L"/tmp/a-song.mp3" || g_dropped[1] != L"/tmp/another-song.mp3")
    {
      printf("FAIL: the files of the drop are not the ones that were dropped\n");
      return 1;
    }

    printf("ok: the files that are dropped on the window reach the window procedure\n");

    /* a drop without files in it is not taken */
    NSPasteboard *empty = [NSPasteboard pasteboardWithUniqueName];
    [empty clearContents];

    MockDrag *nothing = [[MockDrag alloc] init];
    [nothing setPasteboard:empty];

    if ([view performDragOperation:nothing])
    {
      printf("FAIL: a drop without files in it is taken\n");
      return 1;
    }

    if (g_dropMessages != 1)
    {
      printf("FAIL: a drop without files in it reached the window procedure\n");
      return 1;
    }

    printf("ok: a drop without files in it is not taken\n");

    Wasabi::Std::Wnd::destroyWnd(win.hwnd);
    return 0;
  }
}
