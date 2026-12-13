/*
  Runtime test for the mouse handling of the macOS windowing.

  The window of the player did not react to the mouse at all: the view
  swallowed the hit test, so the window server never sent an event to it.
  This test checks that

    - the view of the window takes part in the hit test,
    - a mouse down on the window reaches the window procedure,
    - the window procedure gets the position of the mouse.
*/

#include <bfc/std_math.h>

#define ThreadID CarbonThreadID
#import <AppKit/AppKit.h>
#undef ThreadID

#undef MAX
#undef ABS

#include <precomp.h>
#include <api/wnd/api_window.h>
#include <bfc/wasabi_std_wnd.h>

static int g_mouseDowns = 0;
static int g_mouseUps = 0;
static int g_moves = 0;
static LPARAM g_lastPosition = 0;

/* the keys that were held down when the mouse was moved */
static int g_moveKeys = 0;

/* a minimal Wasabi window that records the mouse messages it gets */
class TestWindow : public ifc_window
{
public:
  LRESULT wndProc(HWND hWnd, UINT uMsg, WPARAM wParam, LPARAM lParam) override
  {
    switch (uMsg)
    {
      case WM_LBUTTONDOWN:
        g_mouseDowns++;
        g_lastPosition = lParam;
        break;
      case WM_LBUTTONUP:
        g_mouseUps++;
        break;
      case WM_MOUSEMOVE:
        g_moves++;
        g_moveKeys = (int)wParam;
        break;
    	default:
    		break;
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
    /*
      The application has to be launched before the window is created:
      a window cannot become the key window before that.
    */
    NSApplication *app = [NSApplication sharedApplication];
    [app setActivationPolicy:NSApplicationActivationPolicyRegular];
    [app finishLaunching];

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

    NSWindow *nswin = (__bridge NSWindow *)win.hwnd;

    Wasabi::Std::Wnd::showWnd(win.hwnd);
    /*
      A click on a window that is not the key window is only used to
      activate the application, so the window has to be the key one before
      the mouse events are sent to it.  That happens while the application
      runs its event loop, so the check is made from there.
    */
    [app activateIgnoringOtherApps:YES];
    [nswin makeKeyAndOrderFront:nil];

    /*
      The mouse events are sent from the event loop of the application,
      because that is the only place where the window server delivers
      them.
    */
    [NSTimer scheduledTimerWithTimeInterval:1.0
                                     repeats:NO
                                       block:^(NSTimer *timer) {
      printf("app active: %d, window key: %d\n", [app isActive], [nswin isKeyWindow]);

      NSView *view = nswin.contentView;
      if (!view)
      {
        printf("FAIL: the window has no content view\n");
        exit(1);
      }

      /*
        The hit test decides whether the view gets the mouse events.  It
        has to answer the view for a point inside of the window.
      */
      NSView *hit = [view hitTest:NSMakePoint(50, 50)];
      printf("hit test: %s\n", hit ? "the view" : "nothing");
      if (!hit)
      {
        printf("FAIL: the view does not take part in the hit test\n");
        exit(1);
      }

      /*
        The mouse down is sent the way the window server sends it.
      */
      NSEvent *down = [NSEvent mouseEventWithType:NSEventTypeLeftMouseDown
                                         location:NSMakePoint(50, 50)
                                    modifierFlags:0
                                        timestamp:0
                                     windowNumber:[nswin windowNumber]
                                          context:nil
                                      eventNumber:1
                                       clickCount:1
                                         pressure:1.0];
      if (!down)
      {
        printf("FAIL: the mouse down of the test cannot be made\n");
        exit(1);
      }
      [app sendEvent:down];

      NSEvent *up = [NSEvent mouseEventWithType:NSEventTypeLeftMouseUp
                                       location:NSMakePoint(50, 50)
                                  modifierFlags:0
                                      timestamp:0
                                   windowNumber:[nswin windowNumber]
                                        context:nil
                                    eventNumber:2
                                     clickCount:1
                                       pressure:0.0];
      if (!up)
      {
        printf("FAIL: the mouse up of the test cannot be made\n");
        exit(1);
      }
      [app sendEvent:up];

      NSEvent *move = [NSEvent mouseEventWithType:NSEventTypeMouseMoved
                                         location:NSMakePoint(60, 40)
                                    modifierFlags:NSEventModifierFlagShift
                                        timestamp:0
                                     windowNumber:[nswin windowNumber]
                                          context:nil
                                      eventNumber:3
                                       clickCount:0
                                         pressure:0.0];
      if (!move)
      {
        printf("FAIL: the move of the mouse of the test cannot be made\n");
        exit(1);
      }
      [app sendEvent:move];

      printf("mouse down: %d, mouse up: %d, mouse move: %d\n",
             g_mouseDowns, g_mouseUps, g_moves);

      /*
        The keys that are held down come with the message of the mouse.
      */
      printf("keys that come with the mouse: %d\n", g_moveKeys);
      if (!(g_moveKeys & MK_SHIFT))
      {
        printf("FAIL: the keys that are held down do not come with the mouse\n");
        fflush(stdout);
        exit(1);
      }

      /*
        The window server only gives a click to the window that is the
        key one.  A window of an application that is not the active one
        gets the click only to wake the application up, and the click
        itself is lost.  That happens when the session has no active
        application at all, for example when the screen is locked, so
        there is nothing to check then.
      */
      if (![app isActive])
      {
        printf("SKIP: the session has no active application, the click is not given to the window\n");
        fflush(stdout);
        exit(77);
      }

      int x = (int)(g_lastPosition & 0xFFFF);
      int y = (int)((g_lastPosition >> 16) & 0xFFFF);
      printf("position of the mouse down: %d,%d\n", x, y);

      /*
        The client area of the window is 300 by 200.  The mouse was put in
        the middle of the window at the point 50,50, and the coordinates
        of the api layer have their origin in the top left corner, so the
        position is 50,150.
      */
      int ok = (g_mouseDowns == 1) && (g_mouseUps == 1) && (g_moves >= 1) &&
               (x == 50) && (y == 150);

      printf("%s\n", ok ? "OK" : "FAIL");
      fflush(stdout);
      exit(ok ? 0 : 1);
    }];

    [app run];

    /* the check is made from the event loop, which ends the program */
    Wasabi::Std::Wnd::destroyWnd(win.hwnd);
    return 1;
  }
}
