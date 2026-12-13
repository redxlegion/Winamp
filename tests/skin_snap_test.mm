/*
  Checks the putting together of the windows of the player.

  The windows are put against each other when they are moved, the same
  way the client of windows puts them there: the edges of them are put
  against the edges of the other window when they are near each other.
*/

#include <stdio.h>

#include "../Src/Winamp/skin/skin_window.h"

static int g_failures = 0;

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

int main()
{
  /* the window that is put is under the other one */
  {
    RECT source = {100, 205, 200, 300};
    RECT dest = {100, 100, 200, 200};

    SkinWindow::snapRectToRect(&source, dest, 10);

    Check(source.top == 200, "the window is put under the other one");
    Check(source.bottom == 295, "the window keeps its size");
  }

  /* the window that is put is over the other one */
  {
    RECT source = {100, 0, 200, 95};
    RECT dest = {100, 100, 200, 200};

    SkinWindow::snapRectToRect(&source, dest, 10);

    Check(source.bottom == 100, "the window is put over the other one");
    Check(source.top == 5, "the window keeps its size");
  }

  /* the window that is put is at the left of the other one */
  {
    RECT source = {0, 100, 95, 200};
    RECT dest = {100, 100, 200, 200};

    SkinWindow::snapRectToRect(&source, dest, 10);

    Check(source.right == 100, "the window is put at the left of the other one");
    Check(source.left == 5, "the window keeps its size");
  }

  /* the window that is put is at the right of the other one */
  {
    RECT source = {195, 100, 290, 200};
    RECT dest = {100, 100, 200, 200};

    SkinWindow::snapRectToRect(&source, dest, 10);

    Check(source.left == 200, "the window is put at the right of the other one");
    Check(source.right == 295, "the window keeps its size");
  }

  /* a window that is far away is not put against the other one */
  {
    RECT source = {100, 600, 200, 700};
    RECT dest = {100, 100, 200, 200};

    SkinWindow::snapRectToRect(&source, dest, 10);

    Check(source.top == 600 && source.left == 100,
          "the window that is far away is not put against the other one");
  }

  /* the distance of the putting together is the one that is given */
  {
    RECT source = {100, 215, 200, 300};
    RECT dest = {100, 100, 200, 200};

    SkinWindow::snapRectToRect(&source, dest, 20);

    Check(source.top == 200, "the window is put against the other one with a bigger distance");

    RECT other = {100, 215, 200, 300};
    SkinWindow::snapRectToRect(&other, dest, 10);

    Check(other.top == 215, "the window is not put against the other one with a smaller distance");
  }

  if (g_failures)
  {
    printf("FAIL\n");
    return 1;
  }

  printf("OK\n");
  return 0;
}
