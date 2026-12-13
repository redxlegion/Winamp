/*
  Checks the mouse of the skin of the player.

  The controls of the skin only work when the mouse of the player reaches
  the skin: the button that is pressed has to be drawn as pressed, the
  switches have to change, and the bars have to follow the mouse.
*/

#include <stdio.h>
#include <string.h>
#include <wchar.h>

#include "../Src/Winamp/skin/skin.h"

/* the buttons of the transport, in the order of the client */
#define BUTTON_PREVIOUS   0
#define BUTTON_PLAY       1
#define BUTTON_PAUSE      2
#define BUTTON_STOP       3
#define BUTTON_NEXT       4

/*
  The places of the buttons of the transport are the ones of the client:
  the row is at 15, 87, and the borders between the buttons are at 38,
  60, 84 and 107.
*/
#define TRANSPORT_TOP    87
#define TRANSPORT_BOTTOM 106
#define TRANSPORT_LEFT   15
#define TRANSPORT_RIGHT  130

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

/* the middle of a button of the transport */
static void ButtonPoint(int which, int *x, int *y)
{
  static const int borders[6] = { 15, 38, 60, 84, 107, 130 };

  *x = (borders[which] + borders[which + 1]) / 2;
  *y = (TRANSPORT_TOP + TRANSPORT_BOTTOM) / 2;
}

int main(int argc, char **argv)
{
  const char *directory = (argc > 1 ? argv[1] : ".");

  wchar_t wide[1024];
  size_t at = 0;
  for (; directory[at] && at < sizeof(wide) - 1; at++)
    wide[at] = (wchar_t)(unsigned char)directory[at];
  wide[at] = 0;

  SkinRenderer skin;
  if (!skin.load(wide, wide))
  {
    printf("FAIL: cannot load the skin of %s\n", directory);
    return 1;
  }

  /*
    The place of the buttons of the transport is the one of the client:
    they come out of the bitmap of the buttons at the place 16, 88, and
    every button is 23 pixels wide.
  */
  int x = 0, y = 0;

  ButtonPoint(BUTTON_PLAY, &x, &y);
  int action = skin.hitTest(x, y);
  Check(action == SKIN_ACTION_BUTTON + BUTTON_PLAY,
        "the button of the play is found at its place");

  ButtonPoint(BUTTON_NEXT, &x, &y);
  action = skin.hitTest(x, y);
  Check(action == SKIN_ACTION_BUTTON + BUTTON_NEXT,
        "the button of the next song is found at its place");

  /* a press of the button of the play holds it down */
  ButtonPoint(BUTTON_PLAY, &x, &y);
  skin.mouseEvent(x, y, 1, 1);
  Check(skin.getPressedButton() == BUTTON_PLAY,
        "the button of the play is held down while the mouse is down");

  /* the release lets it go */
  skin.mouseEvent(x, y, -1, 0);
  Check(skin.getPressedButton() == -1,
        "the button of the play is let go when the mouse comes up");

  /*
    The button that is pressed goes back when the mouse leaves the row
    of the buttons, the same way as in the client of windows.
  */
  ButtonPoint(BUTTON_PLAY, &x, &y);
  skin.mouseEvent(x, y, 1, 1);
  Check(skin.getPressedButton() == BUTTON_PLAY,
        "the button of the play is held down while the mouse is down");
  skin.mouseEvent(200, 40, 0, 1);
  Check(skin.getPressedButton() == -1,
        "the button that is pressed goes back when the mouse leaves the row");

  /* the mouse comes up away from the row: the button goes back too */
  ButtonPoint(BUTTON_NEXT, &x, &y);
  skin.mouseEvent(x, y, 1, 1);
  skin.mouseEvent(200, 40, -1, 0);
  Check(skin.getPressedButton() == -1,
        "the button that is pressed goes back when the mouse comes up");

  /* the switch of the shuffle goes back when the mouse leaves it */
  skin.mouseEvent(180, 95, 1, 1);
  Check(skin.isPressedShuffle(),
        "the switch of the shuffle is held down while the mouse is down");
  skin.mouseEvent(200, 40, 0, 1);
  Check(!skin.isPressedShuffle(),
        "the switch of the shuffle goes back when the mouse leaves it");
  skin.mouseEvent(200, 40, -1, 0);

  /* the switch of the shuffle changes when it is pressed */
  int shuffle = skin.getState()->shuffle;
  skin.mouseEvent(180, 95, 1, 1);
  skin.mouseEvent(180, 95, -1, 0);
  Check(skin.getState()->shuffle != shuffle,
        "the switch of the shuffle changes when it is pressed");

  /* the volume follows the mouse */
  skin.mouseEvent(110, 62, 1, 1);
  skin.mouseEvent(140, 62, 0, 1);
  int volume = skin.getState()->volume;
  Check(volume > 0 && volume < 255,
        "the volume follows the mouse");
  skin.mouseEvent(140, 62, -1, 0);

  /* the place of the song follows the mouse */
  skin.mouseEvent(30, 77, 1, 1);
  skin.mouseEvent(120, 77, 0, 1);
  int position = skin.getState()->position;
  Check(position > 0 && position < 256,
        "the place of the song follows the mouse");
  skin.mouseEvent(120, 77, -1, 0);

  /* the balance of the sound follows the mouse */
  skin.mouseEvent(189, 62, 1, 1);
  skin.mouseEvent(177, 62, 0, 1);
  int balance = skin.getState()->balance;
  Check(balance < 0, "the balance of the sound follows the mouse");

  skin.mouseEvent(189, 62, 1, 1);
  skin.mouseEvent(213, 62, 0, 1);
  Check(skin.getState()->balance > 0,
        "the balance of the sound follows the mouse to the other side");

  /*
    The bar of the balance goes back to the middle when the mouse comes up
    near it, the same way the client of windows does it.
  */
  skin.getState()->balance = 0;
  skin.mouseEvent(189, 62, 1, 1);
  skin.mouseEvent(191, 62, 0, 1);
  Check(skin.getState()->balance > 0 && skin.getState()->balance < 27,
        "the balance of the sound is a little to the side");
  skin.mouseEvent(191, 62, -1, 0);
  Check(skin.getState()->balance == 0,
        "the balance goes back to the middle when the mouse comes up");

  /* the name of the song scrolls when it is too long */
  skin.getState()->songTitle[0] = 0;
  wcscpy(skin.getState()->songTitle,
         L"A Song Of The Player That Goes On And On And Never Ends");
  skin.refresh();
  skin.advanceSongScroll();
  skin.advanceSongScroll();

  /*
    The length of the song is written with the name of it, the same way
    the client of windows writes it.
  */
  {
    wcscpy(skin.getState()->songTitle, L"Test");
    skin.getState()->songLength = -1;
    skin.refresh();

    SkinDCHandle plain = SkinCreateDCForContext(nullptr, SKIN_WINDOW_WIDTH, SKIN_WINDOW_HEIGHT);
    skin.paint(plain);

    skin.getState()->songLength = 185;
    skin.refresh();

    SkinDCHandle withLength = SkinCreateDCForContext(nullptr, SKIN_WINDOW_WIDTH, SKIN_WINDOW_HEIGHT);
    skin.paint(withLength);

    int different = 0;
    for (int y = 27; y < 33; y++)
    {
      for (int x = 111; x < 265; x++)
      {
        if (SkinGetPixel(plain, x, y) != SkinGetPixel(withLength, x, y))
          different++;
      }
    }

    Check(different > 0, "the length of the song is written with the name of it");
  }

  /*
    The name of the song can be taken with the mouse and dragged, the
    same way the client of windows does it.
  */
  {
    wcscpy(skin.getState()->songTitle,
           L"A Song Of The Player That Goes On And On And Never Ends");
    skin.getState()->songLength = -1;
    skin.refresh();

    SkinDCHandle before = SkinCreateDCForContext(nullptr, SKIN_WINDOW_WIDTH, SKIN_WINDOW_HEIGHT);
    skin.paint(before);

    /* the mouse takes the name of the song and drags it */
    skin.mouseEvent(150, 30, 1, 1);
    skin.mouseEvent(140, 30, 0, 1);
    skin.mouseEvent(140, 30, -1, 0);

    SkinDCHandle after = SkinCreateDCForContext(nullptr, SKIN_WINDOW_WIDTH, SKIN_WINDOW_HEIGHT);
    skin.paint(after);

    int different = 0;
    for (int y = 27; y < 33; y++)
    {
      for (int x = 111; x < 265; x++)
      {
        if (SkinGetPixel(before, x, y) != SkinGetPixel(after, x, y))
          different++;
      }
    }

    Check(different > 0, "the mouse can drag the name of the song");
  }

  /* the close button of the title bar closes the player */
  action = skin.hitTest(268, 7);
  Check(action == SKIN_ACTION_CLOSE,
        "the button that closes the player is found at its place");

  /* the button of the menu of the title bar is found too */
  action = skin.hitTest(9, 7);
  Check(action == SKIN_ACTION_MENU,
        "the button of the menu of the title bar is found at its place");

  /* the button that makes the window smaller is found too */
  action = skin.hitTest(248, 7);
  Check(action == SKIN_ACTION_MINIMIZE,
        "the button that makes the window smaller is found at its place");

  /* the button that makes the window a bar is found too */
  action = skin.hitTest(258, 7);
  Check(action == SKIN_ACTION_SHADE,
        "the button that makes the window a bar is found at its place");

  /* the button that opens the files is found */
  action = skin.hitTest(145, 95);
  Check(action == SKIN_ACTION_EJECT,
        "the button that opens the files is found at its place");

  /* the title bar drags the window */
  action = skin.hitTest(100, 5);
  Check(action == SKIN_ACTION_DRAG,
        "the title bar drags the window");

  /*
    The clutter bar is the little row of buttons at the left of the
    window: it has the options of the player in it.
  */
  action = skin.hitTest(14, 27);
  Check(action == SKIN_ACTION_CLUTTER + 0,
        "the button of the options of the clutter bar is found at its place");

  action = skin.hitTest(14, 35);
  Check(action == SKIN_ACTION_CLUTTER + 1,
        "the button of the always on top of the clutter bar is found at its place");

  action = skin.hitTest(14, 43);
  Check(action == SKIN_ACTION_CLUTTER + 2,
        "the button of the information of the clutter bar is found at its place");

  action = skin.hitTest(14, 51);
  Check(action == SKIN_ACTION_CLUTTER + 3,
        "the button of the double size of the clutter bar is found at its place");

  action = skin.hitTest(14, 59);
  Check(action == SKIN_ACTION_CLUTTER + 4,
        "the button of the sound of the clutter bar is found at its place");

  /* the button of the clutter bar is held down while the mouse is down */
  skin.mouseEvent(14, 35, 1, 1);
  Check(skin.getState()->pressedClutter == 1,
        "the button of the clutter bar is held down while the mouse is down");
  skin.mouseEvent(14, 35, -1, 0);
  Check(skin.getState()->pressedClutter == -1,
        "the button of the clutter bar is let go when the mouse comes up");

  /*
    The buttons of the transport of a window that is rolled up into a bar
    are at the place the skin of the classic window has them: they are at
    167, 176, 186, 196 and 206, and the button that opens the files is
    at 215.
  */
  skin.getState()->windowShade = 1;

  action = skin.hitTest(170, 6);
  Check(action == SKIN_ACTION_BUTTON + SKIN_BUTTON_PREVIOUS,
        "the button of the previous song is found in the bar of the window");

  action = skin.hitTest(180, 6);
  Check(action == SKIN_ACTION_BUTTON + SKIN_BUTTON_PLAY,
        "the button of the play is found in the bar of the window");

  action = skin.hitTest(190, 6);
  Check(action == SKIN_ACTION_BUTTON + SKIN_BUTTON_PAUSE,
        "the button of the pause is found in the bar of the window");

  action = skin.hitTest(200, 6);
  Check(action == SKIN_ACTION_BUTTON + SKIN_BUTTON_STOP,
        "the button of the stop is found in the bar of the window");

  action = skin.hitTest(210, 6);
  Check(action == SKIN_ACTION_BUTTON + SKIN_BUTTON_NEXT,
        "the button of the next song is found in the bar of the window");

  action = skin.hitTest(220, 6);
  Check(action == SKIN_ACTION_EJECT,
        "the button that opens the files is found in the bar of the window");

  action = skin.hitTest(235, 6);
  Check(action == SKIN_ACTION_POSITION,
        "the place of the song is found in the bar of the window");

  skin.getState()->windowShade = 0;

  printf("%s\n", g_failures ? "FAIL" : "OK");
  return g_failures ? 1 : 0;
}
