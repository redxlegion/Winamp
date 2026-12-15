/*
  Checks the shape of the window of the player.

  The shape of the window comes out of the region.txt of the skin.  On
  macOS the shape is made with the mask of the layer of the window, so
  the test looks at the mask of the window that the player made.
*/

#include <stdio.h>

#define ThreadID CarbonThreadID
#import <Cocoa/Cocoa.h>
#import <QuartzCore/QuartzCore.h>
#undef ThreadID

#undef MAX
#undef MIN
#undef ABS

#include "../Src/Winamp/skin/skin_window.h"

int main(int argc, char **argv)
{
  @autoreleasepool
  {
    const char *skinDirectory = (argc > 1 ? argv[1] : ".");
    const char *builtin = (argc > 2 ? argv[2] : skinDirectory);

    wchar_t wide[1024];
    wchar_t wideBuiltin[1024];

    size_t at = 0;
    for (; skinDirectory[at] && at < sizeof(wide) - 1; at++)
      wide[at] = (wchar_t)(unsigned char)skinDirectory[at];
    wide[at] = 0;

    at = 0;
    for (; builtin[at] && at < sizeof(wideBuiltin) - 1; at++)
      wideBuiltin[at] = (wchar_t)(unsigned char)builtin[at];
    wideBuiltin[at] = 0;

    SkinWindow window;
    if (!window.create(wide, wideBuiltin))
    {
      printf("FAIL: cannot make the window of the player\n");
      return 1;
    }

    NSWindow *nsWindow = (__bridge NSWindow *)window.hwnd;
    if (!nsWindow)
    {
      printf("FAIL: the player has no window\n");
      return 1;
    }

    NSView *view = nsWindow.contentView;
    if (!view)
    {
      printf("FAIL: the window of the player has no view\n");
      return 1;
    }

    /* the mask of the layer is the shape of the window */
    CAShapeLayer *mask = (CAShapeLayer *)view.layer.mask;
    if (!mask)
    {
      printf("FAIL: the window of the player has no shape\n");
      return 1;
    }

    CGPathRef path = mask.path;
    if (!path)
    {
      printf("FAIL: the shape of the window has no path\n");
      return 1;
    }

    /* the shape has to hold the points of the region of the skin */
    const SkinRegion *region = window.getSkin()->getRegion();
    bool allInside = true;

    for (int i = 0; i < region->numPoints; i++)
    {
      int x = region->points[i * 2];
      int y = region->points[i * 2 + 1];

      /* the layer of the view has the origin in the bottom left */
      CGFloat height = view.bounds.size.height;
      CGPoint point = CGPointMake(x, height - y);

      if (!CGPathContainsPoint(path, NULL, point, NO))
      {
        printf("FAIL: the point %d (%d,%d) is not in the shape of the window\n", i, x, y);
        allInside = false;
      }
    }

    if (!allInside)
      return 1;

    printf("ok: the shape of the window of the player\n");

    /*
      A skin that has no region.txt has the whole window, so the shape of
      the skin that was in use before has to be taken away.
    */
    if (!window.loadSkin(wideBuiltin))
    {
      printf("FAIL: cannot read the skin of the player\n");
      return 1;
    }

    if (view.layer.mask)
    {
      printf("FAIL: the window of the player keeps the shape of the skin that was in use before\n");
      return 1;
    }

    printf("ok: the window of the player has the whole of it when the skin has no region\n");
    return 0;
  }
}
