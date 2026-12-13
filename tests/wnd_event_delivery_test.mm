/*
  Runtime test for the macOS windowing of the Wasabi api layer.

  It creates a window through the window abstraction, lets it paint and
  checks that the paint message reaches the window procedure of the Wasabi
  window.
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
#undef ABS

#include <precomp.h>
#include <api/wnd/api_window.h>
#include <bfc/wasabi_std_wnd.h>

static int g_paints = 0;
static int g_messages = 0;
static UINT g_lastMessage = 0;

/* a minimal Wasabi window that just records the messages it gets */
class TestWindow : public ifc_window
{
public:
  LRESULT wndProc(HWND hWnd, UINT uMsg, WPARAM wParam, LPARAM lParam) override
  {
    g_messages++;
    g_lastMessage = uMsg;
    if (uMsg == WM_PAINT)
      g_paints++;
    return 0;
  }

  int _dispatch(int msg, void *retval, void **params = 0, int nparam = 0) override { return 0; }
  virtual OSWINDOWHANDLE getOsWindowHandle() { return hwnd; }
  virtual OSMODULEHANDLE getOsModuleHandle() { return 0; }
  virtual int getPreferences(int what) { return 0; }
  virtual void setPreferences(int what, int v) { }
  virtual ifc_window *rootWndFromPoint(POINT *pt) { return 0; }
  virtual int rootwnd_paintTree(ifc_canvas *canvas, api_region *r) { return 0; }
  virtual ifc_window *getBaseTextureWindow() { return 0; }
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

    printf("window created, valid=%d\n", Wasabi::Std::Wnd::isValidWnd(win.hwnd));

    Wasabi::Std::Wnd::showWnd(win.hwnd);

    /* let the window server draw the window */
    NSApplication *app = [NSApplication sharedApplication];
    [app finishLaunching];

    NSWindow *nswin = (__bridge NSWindow *)win.hwnd;
    [nswin orderFront:nil];
    [nswin displayIfNeeded];

    /* give the window server a moment to send the draw and the events */
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.5]];

    /* the window procedure is called for the paint */
    printf("messages delivered: %d (last=0x%X), paints: %d\n", g_messages, g_lastMessage, g_paints);

    RECT wr;
    Wasabi::Std::Wnd::getWindowRect(win.hwnd, &wr);
    printf("window rect: %d,%d - %d,%d\n", wr.left, wr.top, wr.right, wr.bottom);

    int ok = (g_paints > 0) && (wr.left == 100) && (wr.top == 100) &&
             (wr.right == 400) && (wr.bottom == 300);

    Wasabi::Std::Wnd::destroyWnd(win.hwnd);
    printf("%s\n", ok ? "OK" : "FAIL");
    return ok ? 0 : 1;
  }
}
