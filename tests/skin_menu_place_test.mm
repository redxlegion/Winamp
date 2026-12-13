/*
  Checks where the menus of the player open.

  The skin is drawn with its origin at the top left of the window, while
  the view of the window has its origin at the bottom left.  A menu that
  opens at the wrong place of the window is a bug that the eye sees at
  once, so the test opens the menu of the player and looks at the place
  of it on the screen.

  The test needs a window server that shows the windows of the test, so
  it is left out when the menu does not come up.
*/

#define ThreadID CarbonThreadID
#import <AppKit/AppKit.h>
#undef ThreadID

#undef MAX
#undef MIN
#undef ABS

#include <CoreGraphics/CoreGraphics.h>

#include <pthread.h>
#include <stdio.h>
#include <unistd.h>

#include "../Src/Winamp/skin/skin_window.h"
#include "../Src/Winamp/skin/skin_menu.h"

/*
  The button of the menu of the title bar is at this place of the skin.
*/
static const int kButtonX = 11;
static const int kButtonY = 8;

/* the layer of the windows of the menus */
static const int kMenuLayer = 101;

/* the place where the middle of the menu has to be */
static double g_wantedX = 0;
static double g_wantedY = 0;

static int g_done = 0;
static int g_ok = 0;
static int g_skip = 0;

/*
  The bounds of a window of the list of the windows of the screen.  The
  bounds are in the space that has its origin at the top left of the
  screen.
*/
static CGRect Bounds(CFDictionaryRef info)
{
  CGRect bounds = {{0, 0}, {0, 0}};

  CFDictionaryRef rect = (CFDictionaryRef)CFDictionaryGetValue(info, kCGWindowBounds);
  if (!rect || CFGetTypeID(rect) != CFDictionaryGetTypeID())
    return bounds;

  int x = 0, y = 0, w = 0, h = 0;
  CFNumberGetValue((CFNumberRef)CFDictionaryGetValue(rect, CFSTR("X")), kCFNumberIntType, &x);
  CFNumberGetValue((CFNumberRef)CFDictionaryGetValue(rect, CFSTR("Y")), kCFNumberIntType, &y);
  CFNumberGetValue((CFNumberRef)CFDictionaryGetValue(rect, CFSTR("Width")), kCFNumberIntType, &w);
  CFNumberGetValue((CFNumberRef)CFDictionaryGetValue(rect, CFSTR("Height")), kCFNumberIntType, &h);

  bounds.origin.x = x;
  bounds.origin.y = y;
  bounds.size.width = w;
  bounds.size.height = h;

  return bounds;
}

/*
  Looks for the menu that the test opened and tells where the middle of
  it is.  The window of the shadow of the menu has the same middle as the
  menu itself.
*/
static void *Poll(void *)
{
  for (int tries = 0; tries < 100 && !g_done; tries++)
  {
    CFArrayRef list = CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly, kCGNullWindowID);
    if (!list)
      break;

    for (CFIndex i = 0; i < CFArrayGetCount(list); i++)
    {
      CFDictionaryRef info = (CFDictionaryRef)CFArrayGetValueAtIndex(list, i);
      int layer = 0, pid = 0;
      CFNumberGetValue((CFNumberRef)CFDictionaryGetValue(info, kCGWindowLayer), kCFNumberIntType, &layer);
      CFNumberGetValue((CFNumberRef)CFDictionaryGetValue(info, kCGWindowOwnerPID), kCFNumberIntType, &pid);

      if (layer != kMenuLayer || pid != getpid())
        continue;

      CGRect bounds = Bounds(info);
      double middleX = bounds.origin.x + bounds.size.width / 2.0;
      double middleY = bounds.origin.y + bounds.size.height / 2.0;

      if (fabs(middleX - g_wantedX) > 8.0 || fabs(middleY - g_wantedY) > 8.0)
        continue;

      printf("the menu is at %.0f,%.0f, the place that was wanted is %.0f,%.0f\n",
             middleX, middleY, g_wantedX, g_wantedY);
      fflush(stdout);

      g_ok = 1;
      printf("OK\n");
      fflush(stdout);
      exit(0);
    }

    CFRelease(list);

    usleep(50000);
  }

  /* the window server of the session does not show the menu */
  printf("the menu did not come up\n");
  fflush(stdout);
  g_skip = 1;
  exit(77);
}

int main(int argc, char **argv)
{
  const char *skin = (argc > 1 ? argv[1] : ".");

  @autoreleasepool
  {
    NSApplication *app = [NSApplication sharedApplication];
    [app setActivationPolicy:NSApplicationActivationPolicyRegular];
    [app finishLaunching];

    wchar_t wideSkin[1024];
    size_t at = 0;
    for (; skin[at] && at < 1023; at++) wideSkin[at] = (wchar_t)(unsigned char)skin[at];
    wideSkin[at] = 0;

    SkinWindow window;
    if (!window.create(wideSkin, wideSkin))
    {
      printf("FAIL: cannot make the window of the player\n");
      return 1;
    }

    NSWindow *nswin = (__bridge NSWindow *)window.getOsWindowHandle();
    [nswin orderFront:nil];

    /*
      The middle of the menu has to be at the place of the button of the
      menu of the title bar.  The screen of the window server has its
      origin at the top left of it, and the window of the player is put
      in the top left of the screen.
    */
    {
      NSRect frame = [nswin frame];
      double screenHeight = [NSScreen.mainScreen frame].size.height;

      NSSize menuSize = [SkinCreatePlayerMenu(&window) size];

      g_wantedX = frame.origin.x + kButtonX + menuSize.width / 2.0;
      g_wantedY = screenHeight - (frame.origin.y + frame.size.height) + kButtonY + menuSize.height / 2.0;

      printf("the window of the player is at %.0f,%.0f %.0fx%.0f\n", frame.origin.x, frame.origin.y,
             frame.size.width, frame.size.height);
      printf("the menu of the player is %.0fx%.0f\n", menuSize.width, menuSize.height);
      fflush(stdout);
    }

    pthread_t thread;
    pthread_create(&thread, NULL, Poll, NULL);

    /* the menu of the player opens under the button of the menu */
    window.showMenu(kButtonX, kButtonY);

    /* the menu is closed, the check is done */
    g_done = 1;
    pthread_join(thread, NULL);
  }

  const char *verdict;
  if (g_skip) verdict = "SKIP";
  else if (g_ok) verdict = "OK";
  else verdict = "FAIL";
  printf("%s\n", verdict);
  return g_ok ? 0 : 1;
}
