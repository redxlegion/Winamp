/*
  Runtime test for the cursors of the pointer of the mouse.

  The pointer of the mouse was the one of the system over the whole
  window of the player, and the one that goes to the left and to the
  right over the bar of the sound was the one of macOS, which is a
  divider and not the cursor of the client of windows.  This test checks
  that

    - the pictures of the cursors of the player are read out of the files
      of the skin, with the place of the point of them,
    - the pictures are the ones of the client of windows: the point of
      the cursor of the bar of the sound is at the tip of the pointer,
    - the window asks the client for the shape of the pointer when the
      mouse moves over it, and it gives it the place of the mouse.
*/

#define ThreadID CarbonThreadID
#import <AppKit/AppKit.h>
#undef ThreadID

#undef MIN
#undef MAX
#undef ABS

#include <precomp.h>
#include <api/wnd/api_window.h>
#include <bfc/wasabi_std_wnd.h>

#include "../Src/Winamp/skin/skin_cursor.h"

#include <string.h>

/*
  The place of the skin that is built into the player is given with the
  test, the same way the other tests of the skin are given it.
*/
static std::wstring WidePath(const char *path)
{
  std::wstring out;
  if (!path)
    return out;

  size_t at = 0;
  for (; path[at] && at < 1024; at++)
    out.push_back((wchar_t)(unsigned char)path[at]);

  return out;
}

static int g_failures = 0;

static void Check(bool ok, const char *what)
{
  printf("%s: %s\n", ok ? "ok" : "FAIL", what);
  if (!ok)
    g_failures++;
}

/* the pictures of the cursors that are read */
static int g_setCursors = 0;
static int g_lastX = -1;
static int g_lastY = -1;

/* a window that records the messages of the cursor it gets */
class CursorWindow : public ifc_window
{
public:
  LRESULT wndProc(HWND hWnd, UINT uMsg, WPARAM wParam, LPARAM lParam) override
  {
    if (uMsg == WM_SETCURSOR)
    {
      g_setCursors++;
      g_lastX = (int)(lParam & 0xFFFF);
      g_lastY = (int)((lParam >> 16) & 0xFFFF);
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
  virtual const wchar_t *getId() { return L"cursor"; }
  virtual const wchar_t *getRootWndName() { return L"cursor"; }
  virtual TimerClient *getTimerClient() { return 0; }

  OSWINDOWHANDLE hwnd;
};

/*
  The picture of a cursor is put into a piece of memory, so that the
  places of it can be looked at.
*/
static uint8_t *PictureOf(CGImageRef image, size_t *width, size_t *height)
{
  if (!image)
    return 0;

  size_t w = CGImageGetWidth(image);
  size_t h = CGImageGetHeight(image);
  uint8_t *buffer = (uint8_t *)calloc(w * h * 4, 1);
  if (!buffer)
    return 0;

  CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
  CGContextRef context = CGBitmapContextCreate(buffer, w, h, 8, w * 4, space,
                                                (CGBitmapInfo)kCGImageAlphaPremultipliedLast |
                                                (CGBitmapInfo)kCGBitmapByteOrder32Big);
  CGColorSpaceRelease(space);
  if (!context)
  {
    free(buffer);
    return 0;
  }

  CGContextDrawImage(context, CGRectMake(0, 0, w, h), image);
  CGContextRelease(context);

  *width = w;
  *height = h;
  return buffer;
}

/* two pictures are the same when their places are the same */
static bool SamePicture(CGImageRef one, CGImageRef other)
{
  size_t w1 = 0, h1 = 0, w2 = 0, h2 = 0;
  uint8_t *a = PictureOf(one, &w1, &h1);
  uint8_t *b = PictureOf(other, &w2, &h2);
  if (!a || !b)
  {
    free(a);
    free(b);
    return false;
  }

  bool same = (w1 == w2 && h1 == h2 && memcmp(a, b, w1 * h1 * 4) == 0);
  free(a);
  free(b);
  return same;
}

/*
  The colour of a place of a picture is looked at.
*/
static bool PixelAt(CGImageRef image, int x, int y, bool *opaque)
{
  size_t width = CGImageGetWidth(image);
  size_t height = CGImageGetHeight(image);
  if ((size_t)x >= width || (size_t)y >= height)
    return false;

  uint8_t *buffer = (uint8_t *)calloc(width * height * 4, 1);
  if (!buffer)
    return false;

  CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
  CGContextRef context = CGBitmapContextCreate(buffer, width, height, 8, width * 4, space,
                                                (CGBitmapInfo)kCGImageAlphaPremultipliedLast |
                                                (CGBitmapInfo)kCGBitmapByteOrder32Big);
  CGColorSpaceRelease(space);
  if (!context)
  {
    free(buffer);
    return false;
  }

  CGContextDrawImage(context, CGRectMake(0, 0, width, height), image);
  CGContextRelease(context);

  const uint8_t *pixel = buffer + ((size_t)y * width + x) * 4;
  *opaque = pixel[3] > 128;
  free(buffer);

  return true;
}

int main(int argc, char **argv)
{
  @autoreleasepool
  {
    std::wstring builtin = WidePath(argc > 1 ? argv[1] : ".");

    /*
      The cursors that are built into the player are the ones that are
      used when the skin of the user does not have cursors of its own.
    */
    SkinCursorsLoad(L"", builtin.c_str());

    CGImageRef volume = 0;
    int hotX = -1, hotY = -1;
    Check(SkinCursorGet(SKIN_CURSOR_VOLUME, &volume, &hotX, &hotY),
          "the cursor of the bar of the sound is read");

    if (volume)
    {
      Check(CGImageGetWidth(volume) == 32 && CGImageGetHeight(volume) == 32,
            "the cursor of the bar of the sound is 32 by 32");
      Check(hotX == 0 && hotY == 0, "the point of the cursor is at the tip of the pointer");

      bool opaque = false;
      Check(PixelAt(volume, 0, 0, &opaque) && opaque,
            "the tip of the pointer is seen");
      Check(PixelAt(volume, 31, 31, &opaque) && !opaque,
            "the place that is not of the cursor is not seen");
    }

    /*
      The cursors of the places of the player are the ones of the client
      of windows: the bar of the sound is taken to the left and to the
      right, the sliders of the sound are taken up and down, the button
      that closes the window says that the thing is dangerous, and the
      rest of the window has the ordinary pointer of it.
    */
    CGImageRef equalizer = 0;
    CGImageRef close = 0;
    CGImageRef ordinary = 0;
    Check(SkinCursorGet(SKIN_CURSOR_EQUALIZER_SLIDER, &equalizer, 0, 0) &&
          SkinCursorGet(SKIN_CURSOR_CLOSE, &close, 0, 0) &&
          SkinCursorGet(SKIN_CURSOR_DEFAULT, &ordinary, 0, 0),
          "the cursors of the places of the player are read");

    Check(volume && equalizer && close && ordinary &&
          !SamePicture(volume, equalizer) &&
          !SamePicture(volume, close) &&
          !SamePicture(volume, ordinary),
          "the places of the player have the cursors of their own");

    /* the place of the song is taken to the left and to the right, the
       same way the bar of the sound is */
    CGImageRef position = 0;
    Check(SkinCursorGet(SKIN_CURSOR_POSITION, &position, 0, 0) &&
          SamePicture(volume, position),
          "the place of the song has the cursor of the bar of the sound");

    SkinCursorsUnload();

    /*
      The window asks for the shape of the pointer when the mouse moves
      over it, and the client is asked for it with the place of the
      mouse.
    */
    NSApplication *app = [NSApplication sharedApplication];
    [app setActivationPolicy:NSApplicationActivationPolicyRegular];
    [app finishLaunching];

    CursorWindow win;
    RECT r;
    r.left = 100;
    r.top = 100;
    r.right = 400;
    r.bottom = 300;

    win.hwnd = Wasabi::Std::Wnd::createWnd(&r, 1, 0, 0, 0, &win);
    if (!win.hwnd)
    {
      printf("FAIL: createWnd returned nullptr\n");
      return 1;
    }

    NSWindow *nswin = (__bridge NSWindow *)win.hwnd;
    Wasabi::Std::Wnd::showWnd(win.hwnd);
    [app activateIgnoringOtherApps:YES];
    [nswin makeKeyAndOrderFront:nil];

    NSView *view = nswin.contentView;
    if (!view)
    {
      printf("FAIL: the window has no content view\n");
      return 1;
    }

    /*
      The place of the mouse is the one of the event.
    */
    NSEvent *move = [NSEvent mouseEventWithType:NSEventTypeMouseMoved
                                       location:NSMakePoint(50, 40)
                                  modifierFlags:0
                                      timestamp:0
                                   windowNumber:[nswin windowNumber]
                                        context:nil
                                      eventNumber:1
                                       clickCount:0
                                         pressure:0.0];

    if (!move)
    {
      printf("FAIL: the move of the mouse of the test cannot be made\n");
      return 1;
    }

    [view cursorUpdate:move];

    Check(g_setCursors == 1, "the client is asked for the shape of the pointer");
    Check(g_lastX == 50 && g_lastY == 200 - 40,
          "the client is asked with the place of the mouse");

    /*
      The mouse that moves over the window asks for the shape of the
      pointer again, with
      every move of the mouse.
    */
    g_setCursors = 0;
    NSEvent *other = [NSEvent mouseEventWithType:NSEventTypeMouseMoved
                                        location:NSMakePoint(120, 90)
                                   modifierFlags:0
                                       timestamp:0
                                    windowNumber:[nswin windowNumber]
                                         context:nil
                                       eventNumber:2
                                        clickCount:0
                                          pressure:0.0];

    if (!other)
    {
      printf("FAIL: the move of the mouse of the test cannot be made\n");
      return 1;
    }

    [view cursorUpdate:other];

    Check(g_setCursors == 1, "the client is asked again when the mouse moves");
    Check(g_lastX == 120 && g_lastY == 200 - 90,
          "the client is asked with the new place of the mouse");

    /*
      The mouse that moves over the window asks for the shape of the
      pointer by itself, with every move of the mouse.  The mouse of the test is moved over
      the window of the test, and the window server does the rest.
    */
    g_setCursors = 0;

    [NSTimer scheduledTimerWithTimeInterval:0.5
                                     repeats:NO
                                       block:^(NSTimer *timer) {
      NSRect frame = [nswin frame];
      NSScreen *screen = [nswin screen];
      if (!screen)
        screen = [NSScreen mainScreen];

      /* the place of the mouse is in the coordinates of the screen, that
         have their origin in the top left corner */
      CGPoint p = CGPointMake(NSMidX(frame),
                              screen.frame.size.height - NSMidY(frame));
      CGWarpMouseCursorPosition(p);
      CGAssociateMouseAndMouseCursorPosition(true);
    }];

    [NSTimer scheduledTimerWithTimeInterval:2.0
                                     repeats:NO
                                       block:^(NSTimer *timer) {
      if (![app isActive] || ![nswin isKeyWindow])
      {
        printf("SKIP: the session has no active application, the mouse is not moved\n");
      }
      else
      {
        Check(g_setCursors > 0,
              "the window asks for the shape of the pointer when the mouse moves over it");
      }

      if (g_failures)
      {
        printf("FAILED: %d checks\n", g_failures);
        fflush(stdout);
        exit(1);
      }

      printf("all checks passed\n");
      fflush(stdout);
      exit(0);
    }];

    [app run];

    Wasabi::Std::Wnd::destroyWnd(win.hwnd);
  }

  if (g_failures)
  {
    printf("FAILED: %d checks\n", g_failures);
    return 1;
  }

  printf("all checks passed\n");
  return 0;
}
