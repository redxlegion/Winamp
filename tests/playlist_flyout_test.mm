/*
  Checks the buttons at the bottom of the window of the list of the songs.

  The buttons of the client of windows open a stack of the things that
  they can do, and the stack grows above the button.  The test opens the
  stack of a button, moves the mouse to the thing that is wanted, and
  presses the mouse.
*/

#define ThreadID CarbonThreadID
#import <AppKit/AppKit.h>
#undef ThreadID

#undef MAX
#undef MIN
#undef ABS

#include <api/wnd/api_window.h>
#include <bfc/wasabi_std_wnd.h>

#include <stdio.h>
#include <string.h>
#include <wchar.h>

#include "../Src/Winamp/skin/skin_menu.h"
#include "../Src/Winamp/skin/skin_files.h"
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

/*
  The mouse is put on a place of the window of the list of the songs.
*/
static void Click(SkinPlaylistWindow *window, int x, int y)
{
  window->wndProc(window->hwnd, WM_LBUTTONDOWN, 0, (LPARAM)((y << 16) | x));
  window->wndProc(window->hwnd, WM_LBUTTONUP, 0, (LPARAM)((y << 16) | x));
}

/*
  The mouse is moved to a place of the window of the list of the songs.
*/
static void Move(SkinPlaylistWindow *window, int x, int y)
{
  window->wndProc(window->hwnd, WM_MOUSEMOVE, 0, (LPARAM)((y << 16) | x));
}

/*
  Writes the window of the list of the songs into a picture, so that the
  stack of a button can be seen.
*/
static bool WritePNG(const char *path, SkinDCHandle dc, int width, int height)
{
  uint8_t *bits = SkinGetBits(dc);
  int pitch = SkinGetPitch(dc);
  if (!bits)
    return false;

  CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
  CGContextRef context = CGBitmapContextCreate(NULL, width, height, 8, pitch, space,
                                               (CGBitmapInfo)kCGBitmapByteOrder32Big | (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
  CGColorSpaceRelease(space);
  if (!context)
    return false;

  memcpy(CGBitmapContextGetData(context), bits, (size_t)pitch * height);

  CGImageRef image = CGBitmapContextCreateImage(context);
  CGContextRelease(context);
  if (!image)
    return false;

  CFStringRef pathString = CFStringCreateWithCString(NULL, path, kCFStringEncodingUTF8);
  CFURLRef url = CFURLCreateWithFileSystemPath(NULL, pathString, kCFURLPOSIXPathStyle, false);
  CFRelease(pathString);
  if (!url)
  {
    CGImageRelease(image);
    return false;
  }

  CGImageDestinationRef destination = CGImageDestinationCreateWithURL(url, CFSTR("public.png"), 1, NULL);
  CFRelease(url);
  if (!destination)
  {
    CGImageRelease(image);
    return false;
  }

  CGImageDestinationAddImage(destination, image, NULL);
  bool ok = CGImageDestinationFinalize(destination) != 0;

  CFRelease(destination);
  CGImageRelease(image);
  return ok;
}

/*
  The window of the list of the songs is drawn into a picture.
*/
static void Render(SkinPlaylistWindow *window, const char *path)
{
  SkinDCHandle picture = SkinCreateCompatibleDC(0);
  SkinBitmapHandle canvas = SkinCreateCompatibleBitmap(picture, PLAYLIST_WINDOW_WIDTH,
                                                       PLAYLIST_WINDOW_HEIGHT);
  SkinSelectObject(picture, canvas);
  window->render(picture);

  WritePNG(path, picture, PLAYLIST_WINDOW_WIDTH, PLAYLIST_WINDOW_HEIGHT);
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

    Playback playback;
    window.setPlayback(&playback);

    /* the window of the list of the songs is open */
    window.openPlaylist();
    SkinPlaylistWindow *list = window.getPlaylistWindow();
    Check(list != nullptr, "the window of the list of the songs is open");

    if (!list)
      return 1;

    /* the songs of the player are in the list */
    Playlist *songs = playback.getPlaylist();
    songs->addFile(L"/Music/One Song.mp3");
    songs->addFile(L"/Music/Another Song.mp3");
    songs->select(0, false);

    int height = list->getHeight();

    /*
      The button that chooses the songs opens the stack of the things
      that it can do.
    */
    Click(list, 72, height - 21);
    Check(list->getFlyoutButton() == SkinPlaylistWindow::BUTTON_SELECT,
          "the button that chooses the songs opens its stack");
    Check(list->getFlyoutOption() == 0,
          "the thing under the mouse is the button itself");

    /* the stack is drawn over the list of the songs */
    Render(list, "/tmp/playlist-flyout.png");

    /*
      The mouse goes to the thing that is above the button, and the
      stack follows it.
    */
    Move(list, 72, height - 21 - 18);
    Check(list->getFlyoutOption() == 1,
          "the thing above the button is the one the mouse is on");

    /*
      The thing that is wanted is done when the mouse is pressed, and
      the stack is closed.  The thing above the button that chooses the
      songs is the one that lets go of all of them.
    */
    Click(list, 72, height - 21 - 18);
    Check(list->getFlyoutButton() == SkinPlaylistWindow::BUTTON_NONE,
          "the stack is closed when the thing is done");
    Check(!songs->isSelected(0),
          "the songs that were chosen are let go of");

    /*
      The button that adds the songs opens the stack of the things that
      it can do.
    */
    Click(list, 14, height - 21);
    Check(list->getFlyoutButton() == SkinPlaylistWindow::BUTTON_ADD,
          "the button that adds the songs opens its stack");

    /* the stack has three things in it, the button itself and two above */
    Move(list, 14, height - 21 - 36);
    Check(list->getFlyoutOption() == 2,
          "the thing at the top of the stack is the one the mouse is on");

    Render(list, "/tmp/playlist-flyout-add.png");

    /* the stack is closed when the mouse is pressed away from it */
    Click(list, 60, 40);
    Check(list->getFlyoutButton() == SkinPlaylistWindow::BUTTON_NONE,
          "the stack is closed when the mouse is pressed away from it");

    /*
      The old school behaviour: the thing is done when the mouse comes
      up on the button, without the stack staying open.
    */
    list->setOldSchoolButtons(true);
    songs->select(0, false);
    songs->select(1, true);
    Check(songs->isSelected(1), "the second song is chosen");

    Click(list, 72, height - 21);
    Check(list->getFlyoutButton() == SkinPlaylistWindow::BUTTON_NONE,
          "the stack is closed when the mouse comes up");
    Check(songs->isSelected(0) && songs->isSelected(1),
          "all the songs are chosen by the button that chooses them");

    list->setOldSchoolButtons(false);

    /*
      The button that takes the songs out of the list opens the stack of
      the things that it can do.
    */
    songs->select(0, false);
    Click(list, 43, height - 21);
    Check(list->getFlyoutButton() == SkinPlaylistWindow::BUTTON_REMOVE,
          "the button that takes the songs out opens its stack");

    /* the stack of that button has four things in it */
    Move(list, 43, height - 21 - 54);
    Check(list->getFlyoutOption() == 3,
          "the thing at the top of the stack is the one the mouse is on");

    /* the first thing of the stack takes the songs that are chosen out */
    Click(list, 43, height - 21);
    Check(list->getFlyoutButton() == SkinPlaylistWindow::BUTTON_NONE,
          "the stack is closed when the thing is done");
    Check(songs->getCount() == 1,
          "the song that was chosen is taken out of the list");

    printf("%s\n", g_failures ? "FAIL" : "OK");
    return g_failures ? 1 : 0;
  }
}
