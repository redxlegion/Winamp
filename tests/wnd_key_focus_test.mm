/*
  Checks that the keys of the keyboard only reach the window that has
  them.

  A player that takes the keys of the user while he is writing in
  another application is of no use to him, so the api layer gives the
  keys only to the window that has the keyboard.  The test sends a key
  to a window that does not have it and looks that the window procedure
  of the window does not get it.
*/

/*
  Foundation defines MAX()/ABS() as macros, which clash with the templates
  of the same name in bfc/std_math.h.
*/
#include <bfc/std_math.h>

/*
  AppKit drags in the Carbon scheduler header, which typedefs ThreadID.
  The api layer has a class of the same name, so the Carbon one is renamed
  while the AppKit headers are read.
*/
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

static int g_failures = 0;
static int g_keys = 0;

static void Check(bool ok, const char *what)
{
  if (ok)
  {
    printf("ok: %s\n", what);
  }
  else
  {
    printf("FAIL: %s\n", what);
    g_failures++;
  }
}

/* a minimal Wasabi window that counts the keys that reach it */
class TestWindow : public ifc_window
{
public:
  LRESULT wndProc(HWND hWnd, UINT uMsg, WPARAM wParam, LPARAM lParam) override
  {
    if (uMsg == WM_KEYDOWN || uMsg == WM_CHAR)
      g_keys++;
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
    TestWindow win;
    RECT r;
    r.left = 100;
    r.top = 100;
    r.right = 400;
    r.bottom = 300;

    win.hwnd = Wasabi::Std::Wnd::createWnd(&r, 1, 0, 0, 0, &win);
    if (!win.hwnd)
    {
      printf("FAIL: createWnd returned NULL\n");
      return 1;
    }

    NSApplication *app = [NSApplication sharedApplication];
    [app finishLaunching];

    NSWindow *nswin = (__bridge NSWindow *)win.hwnd;
    NSView *view = nswin.contentView;
    if (!view)
    {
      printf("FAIL: the window has no view\n");
      return 1;
    }

    /* the window is not the one that has the keyboard */
    Check(![nswin isKeyWindow], "the window of the test does not have the keyboard");

    /* a key is pressed on the window */
    NSEvent *event = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                       location:NSZeroPoint
                                  modifierFlags:0
                                      timestamp:0
                                   windowNumber:nswin.windowNumber
                                        context:nil
                                    characters:@"t"
                       charactersIgnoringModifiers:@"t"
                                            isARepeat:NO
                                         keyCode:0];

    if (!event)
    {
      printf("FAIL: the key of the test cannot be made\n");
      return 1;
    }

    [view keyDown:event];

    Check(g_keys == 0,
          "the key does not reach a window that does not have the keyboard");

    /*
      The keys are stopped where every message of the window goes
      through, so no way of them gets past that.  A key that is given to
      the window of the system by hand is stopped there as well.
    */
    {
      NSWindow *window = (__bridge NSWindow *)win.hwnd;
      [window performKeyEquivalent:event];
    }

    Check(g_keys == 0,
          "the key does not reach a window that does not have the keyboard, "
          "whichever way of it is used");

    Wasabi::Std::Wnd::destroyWnd(win.hwnd);

    printf("%s\n", g_failures ? "FAIL" : "OK");
    return g_failures ? 1 : 0;
  }
}
