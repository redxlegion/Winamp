/*
  Checks the shape of the window of the player.

  The shape comes out of the region.txt of the skin: the file holds the
  points of the outline of the window, and the window server is given
  them as the shape of the window.
*/

#include <stdio.h>
#include <string.h>
#include <wchar.h>

#include "../Src/Winamp/skin/skin.h"

int main(int argc, char **argv)
{
  const char *directory = (argc > 1 ? argv[1] : ".");
  const char *builtin = (argc > 2 ? argv[2] : directory);

  wchar_t wide[1024];
  wchar_t wideBuiltin[1024];

  size_t at = 0;
  for (; directory[at] && at < sizeof(wide) - 1; at++)
    wide[at] = (wchar_t)(unsigned char)directory[at];
  wide[at] = 0;

  at = 0;
  for (; builtin[at] && at < sizeof(wideBuiltin) - 1; at++)
    wideBuiltin[at] = (wchar_t)(unsigned char)builtin[at];
  wideBuiltin[at] = 0;

  SkinRenderer skin;
  if (!skin.load(wide, wideBuiltin))
  {
    printf("FAIL: cannot load the skin of %s\n", directory);
    return 1;
  }

  const SkinRegion *region = skin.getRegion();
  printf("points of the shape: %d\n", region->numPoints);

  if (region->numPoints <= 0)
  {
    printf("FAIL: the skin has no shape\n");
    return 1;
  }

  /* the points come in pairs: the x and the y of every point */
  for (int i = 0; i < region->numPoints; i++)
  {
    int x = region->points[i * 2];
    int y = region->points[i * 2 + 1];
    printf("  %d: %d,%d\n", i, x, y);

    if (x < 0 || x > SKIN_WINDOW_WIDTH || y < 0 || y > SKIN_WINDOW_HEIGHT)
    {
      printf("FAIL: the point %d is outside of the window\n", i);
      return 1;
    }
  }

  /* the shape has to be a path that the window server understands */
  CGPathRef path = skin.createRegionPath();
  if (!path)
  {
    printf("FAIL: the shape of the window has no path\n");
    return 1;
  }

  printf("ok: the shape of the window\n");
  CGPathRelease(path);
  return 0;
}
