/*
  Checks the windows of the equalizer and of the playlist.

  The two windows are drawn out of the bitmaps of the skin.  The test opens them, moves the
  bands of the equalizer with the mouse, chooses a song in the playlist
  and looks at the pixels that come out of it.
*/

#define ThreadID CarbonThreadID
#import <AppKit/AppKit.h>
#undef ThreadID

#undef MAX
#undef MIN
#undef ABS

#include <api/wnd/api_window.h>
#include <bfc/wasabi_std_wnd.h>
#include <bfc/platform/platform.h>

#include <CoreGraphics/CoreGraphics.h>
#include <ImageIO/ImageIO.h>

#include <stdio.h>
#include <string.h>
#include <wchar.h>

#include <sys/stat.h>
#include <unistd.h>

#include "../Src/Winamp/skin/skin_menu.h"
#include "../Src/Winamp/skin/skin_files.h"
#include "../Src/Winamp/skin/skin_window.h"

static int g_failures = 0;

/*
  The window of the player, with the panel of the system replaced by the
  song of the test, so that the test does not have to wait for the user.
*/
class TestWindow : public SkinWindow
{
public:
  void setSong(const wchar_t *song) { wcscpy(this->song, song); }

  /* the actions of the player that the window asks for */
  int lastAction;
  int actionCount;

  TestWindow() : lastAction(-1), actionCount(0)
  {
    setOnAction(OnAction, this);
  }

protected:
  bool askForFiles(std::vector<std::wstring> &names) override
  {
    names.push_back(song);
    return true;
  }

private:
  static void OnAction(void *context, int action)
  {
    TestWindow *window = (TestWindow *)context;
    window->lastAction = action;
    window->actionCount++;
  }

  wchar_t song[1024];
};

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
  Writes a wave file with a tone in it, so that there is a song to play.
*/
static bool WriteWave(const char *path, int milliseconds, int rate)
{
  FILE *file = fopen(path, "wb");
  if (!file)
    return false;

  int samples = rate * milliseconds / 1000;
  int dataBytes = samples * 2 * 2;

  unsigned char header[44];
  memcpy(header, "RIFF", 4);
  header[4] = (unsigned char)((dataBytes + 36) & 0xFF);
  header[5] = (unsigned char)(((dataBytes + 36) >> 8) & 0xFF);
  header[6] = (unsigned char)(((dataBytes + 36) >> 16) & 0xFF);
  header[7] = (unsigned char)(((dataBytes + 36) >> 24) & 0xFF);
  memcpy(header + 8, "WAVEfmt ", 8);
  header[16] = 16;
  header[17] = 0;
  header[18] = 0;
  header[19] = 0;
  header[20] = 1;
  header[21] = 0;
  header[22] = 2;
  header[23] = 0;
  header[24] = (unsigned char)(rate & 0xFF);
  header[25] = (unsigned char)((rate >> 8) & 0xFF);
  header[26] = (unsigned char)((rate >> 16) & 0xFF);
  header[27] = (unsigned char)((rate >> 24) & 0xFF);
  header[28] = (unsigned char)((rate * 4) & 0xFF);
  header[29] = (unsigned char)(((rate * 4) >> 8) & 0xFF);
  header[30] = (unsigned char)(((rate * 4) >> 16) & 0xFF);
  header[31] = (unsigned char)(((rate * 4) >> 24) & 0xFF);
  header[32] = 4;
  header[33] = 0;
  header[34] = 16;
  header[35] = 0;
  memcpy(header + 36, "data", 4);
  header[40] = (unsigned char)(dataBytes & 0xFF);
  header[41] = (unsigned char)((dataBytes >> 8) & 0xFF);
  header[42] = (unsigned char)((dataBytes >> 16) & 0xFF);
  header[43] = (unsigned char)((dataBytes >> 24) & 0xFF);

  fwrite(header, 1, sizeof(header), file);

  for (int i = 0; i < samples; i++)
  {
    double phase = 2.0 * 3.14159265358979 * 440.0 * i / rate;
    short sample = (short)(sin(phase) * 10000.0);

    for (int channel = 0; channel < 2; channel++)
    {
      unsigned char bytes[2];
      bytes[0] = (unsigned char)(sample & 0xFF);
      bytes[1] = (unsigned char)((sample >> 8) & 0xFF);
      fwrite(bytes, 1, 2, file);
    }
  }

  fclose(file);
  return true;
}

/*
  The number of the green pixels in a part of a window.  The letters are
  drawn with the edges of the system, so the colour of them is not always
  the same.
*/
static int CountGreenPixels(SkinDCHandle dc, int left, int top, int right, int bottom)
{
  int count = 0;

  for (int y = top; y < bottom; y++)
  {
    for (int x = left; x < right; x++)
    {
      SkinColor color = SkinGetPixel(dc, x, y);

      int red = (int)(color & 0xFF);
      int green = (int)((color >> 8) & 0xFF);
      int blue = (int)((color >> 16) & 0xFF);

      if (green > 100 && red < 100 && blue < 100)
        count++;
    }
  }

  return count;
}

/*
  The number of the pixels of the window that are not fully opaque.  The
  windows of the player are drawn on the desktop, so a pixel that lets
  the desktop through is a bug.
*/
static int CountTransparentPixels(SkinDCHandle dc, int width, int height)
{
  int count = 0;

  for (int y = 0; y < height; y++)
  {
    for (int x = 0; x < width; x++)
    {
      SkinColor color = SkinGetPixel(dc, x, y);
      if (((color >> 24) & 0xFF) != 255)
        count++;
    }
  }

  return count;
}

/*
  Writes what the window looks like into a file, so that it can be looked
  at.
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

int main(int argc, char **argv)
{
  const char *skin = (argc > 1 ? argv[1] : ".");
  const char *plugins = (argc > 2 ? argv[2] : "plugins");
  const char *song = (argc > 3 ? argv[3] : "/tmp/winamp-windows-test.wav");

  @autoreleasepool
  {
    if (!WriteWave(song, 3000, 44100))
    {
      printf("FAIL: cannot make the song of the test\n");
      return 1;
    }

    NSApplication *app = [NSApplication sharedApplication];
    [app setActivationPolicy:NSApplicationActivationPolicyRegular];
    [app finishLaunching];

    wchar_t wideSkin[1024];
    wchar_t widePlugins[1024];
    wchar_t wideSong[1024];

    size_t at = 0;
    for (; skin[at] && at < 1023; at++) wideSkin[at] = (wchar_t)(unsigned char)skin[at];
    wideSkin[at] = 0;

    at = 0;
    for (; plugins[at] && at < 1023; at++) widePlugins[at] = (wchar_t)(unsigned char)plugins[at];
    widePlugins[at] = 0;

    at = 0;
    for (; song[at] && at < 1023; at++) wideSong[at] = (wchar_t)(unsigned char)song[at];
    wideSong[at] = 0;

    TestWindow window;
    if (!window.create(wideSkin, wideSkin))
    {
      printf("FAIL: cannot make the window of the player\n");
      return 1;
    }

    /* the keys of the player are only taken while the player is in front */
    [NSApp activateIgnoringOtherApps:YES];

    /*
      The letters of the keys of the player are only taken while the
      player has the keyboard of the system.  A session that has no
      active application has no window with the keyboard, so the secret
      word of the client of windows cannot be written there.
    */
    bool hasKeyboard = [NSApp isActive];

    window.setSong(wideSong);

    Playback playback;
    playback.setPluginDirectory(widePlugins);
    window.setPlayback(&playback);

    /* the songs of the player are in the list */
    Playlist *list = playback.getPlaylist();
    list->addFile(wideSong);
    list->addFile(L"/Music/Another Song.mp3");

    /*
      The list of the songs can be written and read before the window of
      it is open.
    */
    Check(window.getPlaylistWindow()->saveToFile(L"/tmp/winamp-test-playlist-open.m3u"),
          "the list of the songs is written before the window of it is open");
    Check(window.getPlaylistWindow()->loadFromFile(L"/tmp/winamp-test-playlist-open.m3u"),
          "the list of the songs is read before the window of it is open");
    Check(list->getCount() == 2, "the list that is read has the songs of it");

    /*
      The time of a song is read out of the file when it is put in the
      list, without playing it.
    */
    {
      int before = list->getCount();

      const wchar_t *files[1] = { wideSong };
      playback.addFiles(files, 1);

      Check(list->getCount() == before + 1, "the song is in the list");
      Check(list->getLength(before) > 0,
            "the time of the song is read out of the file");

      int total = 0;
      for (int i = 0; i < list->getCount(); i++)
      {
        int length = list->getLength(i);
        if (length > 0)
          total += length;
      }

      Check(total == list->getLength(before),
            "the time of all the songs of the list is the sum of them");
    }

    /* ---------------------------------------------------------------- */
    /* the equalizer                                                     */
    /* ---------------------------------------------------------------- */

    window.openEqualizer();
    Check(window.isEqualizerOpen(), "the window of the equalizer opens");

    SkinEqualizerWindow *equalizer = window.getEqualizerWindow();
    Check(equalizer != NULL && equalizer->hwnd != 0, "the equalizer has a window");

    /* the equalizer is drawn out of the bitmap of the skin */
    SkinDCHandle picture = SkinCreateCompatibleDC(0);
    SkinBitmapHandle canvas = SkinCreateCompatibleBitmap(picture, EQUALIZER_WINDOW_WIDTH,
                                                         EQUALIZER_WINDOW_HEIGHT);
    SkinSelectObject(picture, canvas);
    equalizer->render(picture);

    Check(SkinGetPixel(picture, 0, 0) != SkinGetPixel(picture, 275 - 1, 116 - 1),
          "the equalizer is not empty");

    Check(CountTransparentPixels(picture, EQUALIZER_WINDOW_WIDTH, EQUALIZER_WINDOW_HEIGHT) == 0,
          "the window of the equalizer is opaque");

    WritePNG("/tmp/equalizer.png", picture, EQUALIZER_WINDOW_WIDTH, EQUALIZER_WINDOW_HEIGHT);

    /* the window of the equalizer is made twice the size */
    equalizer->setDoubleSize(true);
    Check(equalizer->getWidth() == EQUALIZER_WINDOW_WIDTH * 2 &&
          equalizer->getHeight() == EQUALIZER_WINDOW_HEIGHT * 2,
          "the window of the equalizer is made twice the size");

    /* the drawing of the equalizer is made in the size of the skin and
       put on the display twice the size */
    SkinDCHandle bigPicture = SkinCreateCompatibleDC(0);
    SkinBitmapHandle bigCanvas = SkinCreateCompatibleBitmap(bigPicture,
                                                             EQUALIZER_WINDOW_WIDTH * 2,
                                                             EQUALIZER_WINDOW_HEIGHT * 2);
    SkinSelectObject(bigPicture, bigCanvas);
    SkinDCHandle smallPicture = SkinCreateCompatibleDC(0);
    SkinBitmapHandle smallCanvas = SkinCreateCompatibleBitmap(smallPicture,
                                                               EQUALIZER_WINDOW_WIDTH,
                                                               EQUALIZER_WINDOW_HEIGHT);
    SkinSelectObject(smallPicture, smallCanvas);
    equalizer->render(smallPicture);
    SkinStretchBlt(bigPicture, 0, 0, EQUALIZER_WINDOW_WIDTH * 2, EQUALIZER_WINDOW_HEIGHT * 2,
                   smallPicture, 0, 0, EQUALIZER_WINDOW_WIDTH, EQUALIZER_WINDOW_HEIGHT, SRCCOPY);
    WritePNG("/tmp/equalizer-double.png", bigPicture, EQUALIZER_WINDOW_WIDTH * 2,
             EQUALIZER_WINDOW_HEIGHT * 2);

    equalizer->setDoubleSize(false);
    Check(equalizer->getWidth() == EQUALIZER_WINDOW_WIDTH &&
          equalizer->getHeight() == EQUALIZER_WINDOW_HEIGHT,
          "the window of the equalizer comes back to the size of the client");

    /* the mouse moves a band of the equalizer */
    Equalizer *bands = playback.getEqualizer();
    Check(bands->getBand(0) == EQUALIZER_MIDDLE, "the bands of the equalizer are in the middle");

    /* the first band of the equalizer is at x=78, the mouse at the top
       of it makes it go up, which means that it gets more sound */
    equalizer->wndProc(equalizer->hwnd, WM_LBUTTONDOWN, 0, (LPARAM)((45 << 16) | 78));
    equalizer->wndProc(equalizer->hwnd, WM_MOUSEMOVE, 0, (LPARAM)((45 << 16) | 78));
    equalizer->wndProc(equalizer->hwnd, WM_LBUTTONUP, 0, (LPARAM)((45 << 16) | 78));

    Check(bands->getBand(0) < EQUALIZER_MIDDLE, "the mouse moves the band of the equalizer");

    /*
      The keys of the keyboard move the bands of the sound.
    */
    {
      int before = bands->getBand(4);
      LPARAM shift = (LPARAM)(((DWORD)KEY_MOD_SHIFT) << 16);

      equalizer->wndProc(equalizer->hwnd, WM_CHAR, 'T', shift);
      Check(bands->getBand(4) == before - 2,
            "the letter T takes the band of the sound down");

      equalizer->wndProc(equalizer->hwnd, WM_CHAR, '5', shift);
      Check(bands->getBand(4) == before,
            "the number 5 takes the band of the sound up");
    }

    /* the switch of the equalizer turns the bands on */
    Check(!bands->isEnabled(), "the equalizer is off at the start");
    equalizer->wndProc(equalizer->hwnd, WM_LBUTTONDOWN, 0, (LPARAM)((22 << 16) | 20));
    equalizer->wndProc(equalizer->hwnd, WM_LBUTTONUP, 0, (LPARAM)((22 << 16) | 20));
    Check(bands->isEnabled(), "the switch of the equalizer turns it on");

    /*
      A double click on the title of the equalizer rolls the window up
      into a bar.
    */
    Check(!equalizer->isShaded(), "the equalizer is not rolled up at the start");
    equalizer->wndProc(equalizer->hwnd, WM_LBUTTONDBLCLK, 0, (LPARAM)((5 << 16) | 100));
    Check(equalizer->isShaded(), "a double click on the title of the equalizer rolls it up");

    equalizer->wndProc(equalizer->hwnd, WM_LBUTTONDBLCLK, 0, (LPARAM)((5 << 16) | 100));
    Check(!equalizer->isShaded(), "a double click on the title of the equalizer brings it back");

    /* ---------------------------------------------------------------- */
    /* the buttons of the main window                                     */
    /* ---------------------------------------------------------------- */

    /*
      The button of the equalizer of the main window opens the window of
      the equalizer and closes it again.  The state of the skin is what decides.
    */
    window.closeEqualizer();
    Check(!window.isEqualizerOpen(), "the window of the equalizer closes");

    window.wndProc(window.hwnd, WM_LBUTTONDOWN, 0, (LPARAM)((58 << 16) | 219));
    window.wndProc(window.hwnd, WM_LBUTTONUP, 0, (LPARAM)((58 << 16) | 219));
    Check(window.isEqualizerOpen(),
          "the button of the equalizer opens the window of the equalizer");

    window.wndProc(window.hwnd, WM_LBUTTONDOWN, 0, (LPARAM)((58 << 16) | 219));
    window.wndProc(window.hwnd, WM_LBUTTONUP, 0, (LPARAM)((58 << 16) | 219));
    Check(!window.isEqualizerOpen(),
          "the button of the equalizer closes the window of the equalizer");

    /* the button of the playlist opens the window of the playlist */
    window.closePlaylist();
    window.wndProc(window.hwnd, WM_LBUTTONDOWN, 0, (LPARAM)((58 << 16) | 250));
    window.wndProc(window.hwnd, WM_LBUTTONUP, 0, (LPARAM)((58 << 16) | 250));
    Check(window.isPlaylistOpen(),
          "the button of the playlist opens the window of the playlist");

    /*
      The button of the play of the transport plays the song that is
      chosen in the list.
    */
    /* the play button is not pressed here */

    /*
      The button that opens the files asks for the songs, and they take
      the place of the songs of the list.
    */
    window.wndProc(window.hwnd, WM_LBUTTONDOWN, 0, (LPARAM)((95 << 16) | 145));
    window.wndProc(window.hwnd, WM_LBUTTONUP, 0, (LPARAM)((95 << 16) | 145));
    Check(list->getCount() == 1,
          "the button that opens the files takes the place of the songs of the list");
    Check(list->getFile(0) && wcscmp(list->getFile(0), wideSong) == 0,
          "the song that was chosen is in the list of the player");

    /* the songs of the player are in the list again */
    list->addFile(L"/Music/Another Song.mp3");

    /* ---------------------------------------------------------------- */
    /* the playlist                                                      */
    /* ---------------------------------------------------------------- */

    window.openPlaylist();
    Check(window.isPlaylistOpen(), "the window of the playlist opens");

    SkinPlaylistWindow *playlist = window.getPlaylistWindow();
    Check(playlist != NULL && playlist->hwnd != 0, "the playlist has a window");

    /*
      The window of the player that is in front of the other windows
      puts the windows of the playlist and of the equalizer in front
      with it.
    */
    window.openEqualizer();
    window.setAlwaysOnTop(true);

    Check((__bridge NSWindow *)window.hwnd != nil &&
          [(__bridge NSWindow *)window.hwnd level] == NSFloatingWindowLevel,
          "the window of the player is in front");

    Check([(__bridge NSWindow *)equalizer->hwnd level] == NSFloatingWindowLevel,
          "the window of the equalizer is in front with the window of the player");

    Check([(__bridge NSWindow *)playlist->hwnd level] == NSFloatingWindowLevel,
          "the window of the playlist is in front with the window of the player");

    window.setAlwaysOnTop(false);

    Check([(__bridge NSWindow *)playlist->hwnd level] == NSNormalWindowLevel,
          "the window of the playlist is not in front when the option is off");

    SkinDCHandle listPicture = SkinCreateCompatibleDC(0);
    SkinBitmapHandle listCanvas = SkinCreateCompatibleBitmap(listPicture, PLAYLIST_WINDOW_WIDTH,
                                                              PLAYLIST_WINDOW_HEIGHT);
    SkinSelectObject(listPicture, listCanvas);
    playlist->render(listPicture);

    /*
      The songs of the list are written with the colour of the skin, so
      the green of the text of the songs has to be in the list.
    */
    int green = CountGreenPixels(listPicture, 12, 20, PLAYLIST_WINDOW_WIDTH - 20, 78);
    Check(green > 0, "the songs of the list are written in the list");

    Check(CountTransparentPixels(listPicture, PLAYLIST_WINDOW_WIDTH, PLAYLIST_WINDOW_HEIGHT) == 0,
          "the window of the playlist is opaque");

    /* the number of the songs is in the bar at the bottom */
    int countGreen = CountGreenPixels(listPicture, 186, PLAYLIST_WINDOW_HEIGHT - 16,
                                      PLAYLIST_WINDOW_WIDTH - 45, PLAYLIST_WINDOW_HEIGHT - 6);
    Check(countGreen > 0, "the number of the songs is in the bar at the bottom");

    /*
      The number of the song is written in front of its name in the list.
    */
    {
      /* the list is written with the numbers and without them */
      window.getSkin()->getState()->showNumbersInPlaylist = 1;
      window.refresh();

      SkinDCHandle withNumbers = SkinCreateCompatibleDC(0);
      SkinBitmapHandle withCanvas = SkinCreateCompatibleBitmap(withNumbers,
                                                               PLAYLIST_WINDOW_WIDTH,
                                                               PLAYLIST_WINDOW_HEIGHT);
      SkinSelectObject(withNumbers, withCanvas);
      playlist->render(withNumbers);

      window.getSkin()->getState()->showNumbersInPlaylist = 0;
      window.refresh();
      playlist->render(listPicture);

      int different = 0;
      for (int y = 20; y < 78; y++)
      {
        for (int x = 12; x < PLAYLIST_WINDOW_WIDTH - 20; x++)
        {
          if (SkinGetPixel(listPicture, x, y) != SkinGetPixel(withNumbers, x, y))
            different++;
        }
      }

      Check(different > 0,
            "the number of the song is written in front of its name in the list");
    }

    WritePNG("/tmp/playlist.png", listPicture, PLAYLIST_WINDOW_WIDTH, PLAYLIST_WINDOW_HEIGHT);

    /* the name of the song is in the list */
    const wchar_t *title = list->getTitle(1);
    Check(title && wcscmp(title, L"Another Song") == 0,
          "the name of the song comes out of the name of the file");

    /* the mouse chooses a song of the list */
    playlist->wndProc(playlist->hwnd, WM_LBUTTONDOWN, 0, (LPARAM)((30 << 16) | 40));
    playlist->wndProc(playlist->hwnd, WM_LBUTTONUP, 0, (LPARAM)((30 << 16) | 40));

    Check(list->isSelected(0), "the mouse chooses a song of the list");

    /*
      A double click on the title of the list rolls the window up into a
      bar.
    */
    Check(!playlist->isShaded(), "the list is not rolled up at the start");
    playlist->wndProc(playlist->hwnd, WM_LBUTTONDBLCLK, 0, (LPARAM)((5 << 16) | 100));
    Check(playlist->isShaded(), "a double click on the title of the list rolls it up");

    playlist->wndProc(playlist->hwnd, WM_LBUTTONDBLCLK, 0, (LPARAM)((5 << 16) | 100));
    Check(!playlist->isShaded(), "a double click on the title of the list brings it back");

    /*
      A song is taken with the mouse and put in another place of the
      list.
    */
    {
      list->clear();
      list->addFile(L"/Music/one.mp3");
      list->addFile(L"/Music/two.mp3");
      list->addFile(L"/Music/three.mp3");
      list->setInfo(0, L"One", 100);
      list->setInfo(1, L"Two", 200);
      list->setInfo(2, L"Three", 300);

      /* the first song of the list is taken with the mouse */
      int top = playlist->songTop(0);
      playlist->wndProc(playlist->hwnd, WM_LBUTTONDOWN, 0, (LPARAM)((top << 16) | 40));

      /* the mouse goes to the third song of the list */
      int to = playlist->songTop(2);
      playlist->wndProc(playlist->hwnd, WM_MOUSEMOVE, 0, (LPARAM)((to << 16) | 40));
      playlist->wndProc(playlist->hwnd, WM_LBUTTONUP, 0, (LPARAM)((to << 16) | 40));

      const wchar_t *moved = list->getTitle(2);
      Check(moved && wcscmp(moved, L"One") == 0,
            "a song is taken with the mouse to another place of the list");
      Check(list->getCount() == 3, "the list of the songs keeps its songs");
    }

    /*
      A song whose name has the text of it in it is looked for in the
      list.
    */
    {
      list->clear();
      list->addFile(L"/Music/one.mp3");
      list->addFile(L"/Music/two.mp3");
      list->setInfo(0, L"One", 100);
      list->setInfo(1, L"Two", 200);

      Check(playlist->findSong(L"Two") == 1, "the song with the text of it in it is found");
      Check(playlist->findSong(L"Nothing") == -1, "a song that is not there is not found");

      /* the song that is found is shown in the list */
      playlist->showSong(1);
      Check(list->isSelected(1), "the song that is found is the one that is chosen");
    }

    /* the songs that are chosen are taken out of the list */
    int countBefore = list->getCount();
    playlist->wndProc(playlist->hwnd, WM_LBUTTONDOWN, 0, (LPARAM)((30 << 16) | 40));
    playlist->wndProc(playlist->hwnd, WM_LBUTTONUP, 0, (LPARAM)((30 << 16) | 40));

    /*
      The buttons of the list open their menus.
    */
    Check(SkinCreatePlaylistAddMenu().itemArray.count >= 2,
          "the menu that adds songs to the list has the things that are done with it");
    Check(SkinCreatePlaylistRemoveMenu().itemArray.count >= 3,
          "the menu that takes songs out of the list has the things that are done with it");
    Check(SkinCreatePlaylistSelectMenu().itemArray.count >= 3,
          "the menu that chooses the songs of the list has the things that are done with it");
    Check(SkinCreatePlaylistMiscMenu().itemArray.count >= 1,
          "the menu of the other things with the list has the things that are done with it");
    Check(SkinCreatePlaylistListMenu().itemArray.count >= 3,
          "the menu of the options of the list has the things that are done with it");

    playlist->removeSelected();
    Check(list->getCount() == countBefore - 1,
          "the song that is chosen is taken out of the list");

    /*
      The list of the songs is written in a file and read from one, the
      same way the client of windows does it.
    */
    {
      list->clear();
      list->addFile(L"/Music/first song.mp3");
      list->addFile(L"/Music/second song.mp3");
      list->setInfo(0, L"First Song", 120);
      list->setInfo(1, L"Second Song", 240);

      Check(playlist->saveToFile(L"/tmp/winamp-test-playlist.m3u"),
            "the list of the songs is written in a file");
      Check(playlist->saveToFile(L"/tmp/winamp-test-playlist.pls"),
            "the list of the songs is written in a file of the client of windows");

      int count = list->getCount();

      Check(playlist->loadFromFile(L"/tmp/winamp-test-playlist.m3u"),
            "the list of the songs is read from a file");
      Check(list->getCount() == count, "the list that is read has the songs of it");
      Check(wcscmp(list->getFile(0), L"/Music/first song.mp3") == 0,
            "the song that is read has the name of its file");
      Check(wcscmp(list->getTitle(0), L"First Song") == 0,
            "the song that is read has the name of it");
      Check(list->getLength(1) == 240, "the song that is read has the time of it");

      Check(playlist->loadFromFile(L"/tmp/winamp-test-playlist.pls"),
            "the list of the songs is read from a file of the client of windows");
      Check(list->getCount() == count, "the list that is read has the songs of it");
      Check(wcscmp(list->getTitle(1), L"Second Song") == 0,
            "the song that is read has the name of it");
      Check(list->getLength(1) == 240, "the song that is read has the time of it");

      /* the song of the test goes back in the list */
      list->clear();
      list->addFile(wideSong);
    }

    /*
      The songs of a file of the client of windows are in their order.
    */
    {
      list->clear();

      wchar_t name[64];

      for (int i = 1; i <= 12; i++)
      {
        swprintf(name, 64, L"/Music/song %d.mp3", i);
        list->addFile(name);
      }

      Check(playlist->saveToFile(L"/tmp/winamp-test-playlist.pls"),
            "the list of the songs is written in a file of the client of windows");
      Check(playlist->loadFromFile(L"/tmp/winamp-test-playlist.pls"),
            "the list of the songs is read from a file of the client of windows");

      Check(list->getCount() == 12, "the list that is read has all of its songs");

      bool inOrder = true;
      for (int i = 0; i < list->getCount(); i++)
      {
        swprintf(name, 64, L"/Music/song %d.mp3", i + 1);
        if (wcscmp(list->getFile(i), name) != 0)
          inOrder = false;
      }

      Check(inOrder, "the songs of the list that is read are in their order");

      /* the song of the test goes back in the list */
      list->clear();
      list->addFile(wideSong);
    }

    /* the grip at the corner makes the window another size */
    Check(playlist->getHeight() == PLAYLIST_WINDOW_HEIGHT,
          "the window of the playlist has the size of the client of windows");

    playlist->wndProc(playlist->hwnd, WM_LBUTTONDOWN, 0, (LPARAM)((110 << 16) | 270));
    playlist->wndProc(playlist->hwnd, WM_MOUSEMOVE, 0, (LPARAM)((140 << 16) | 270));
    playlist->wndProc(playlist->hwnd, WM_LBUTTONUP, 0, (LPARAM)((140 << 16) | 270));

    Check(playlist->getHeight() > PLAYLIST_WINDOW_HEIGHT,
          "the grip at the corner makes the window of the playlist bigger");

    /* the grip at the corner makes the window wider too */
    {
      int grip = playlist->getHeight() - 10;
      playlist->wndProc(playlist->hwnd, WM_LBUTTONDOWN, 0, (LPARAM)((grip << 16) | 270));
      playlist->wndProc(playlist->hwnd, WM_MOUSEMOVE, 0, (LPARAM)((grip << 16) | 295));
      playlist->wndProc(playlist->hwnd, WM_LBUTTONUP, 0, (LPARAM)((grip << 16) | 295));
    }

    Check(playlist->getWidth() > PLAYLIST_WINDOW_WIDTH,
          "the grip at the corner makes the window of the playlist wider");

    /*
      The window on the screen is the size that the grip made it, and not
      only the picture of it.
    */
    {
      NSWindow *window = (__bridge NSWindow *)playlist->hwnd;
      Check(window && (int)window.frame.size.width == playlist->getWidth() &&
            (int)window.frame.size.height == playlist->getHeight(),
            "the window of the playlist on the screen is the size of the grip");
    }

    /*
      The grip of the corner goes away when the window grows, so the
      window has to go on growing while the mouse is held down, even when
      the mouse comes out of the corner.
    */
    {
      int height = playlist->getHeight();
      int width = playlist->getWidth();

      /* the grip of the corner of the window that is big now */
      int gripX = width - 5;
      int gripY = height - 5;

      playlist->wndProc(playlist->hwnd, WM_LBUTTONDOWN, 0, (LPARAM)((gripY << 16) | gripX));
      /* the mouse comes out of the corner, the window grows all the same */
      playlist->wndProc(playlist->hwnd, WM_MOUSEMOVE, 0, (LPARAM)((gripY << 16) | gripX));
      playlist->wndProc(playlist->hwnd, WM_MOUSEMOVE, 0, (LPARAM)((gripY << 16) | (gripX + 30)));
      playlist->wndProc(playlist->hwnd, WM_LBUTTONUP, 0, (LPARAM)((gripY << 16) | (gripX + 30)));

      Check(playlist->getWidth() > width,
            "the window of the playlist goes on growing when the mouse leaves the corner");
    }

    /* the window is drawn again in its new size */
    {
      SkinDCHandle bigger = SkinCreateCompatibleDC(0);
      SkinBitmapHandle biggerCanvas = SkinCreateCompatibleBitmap(bigger, PLAYLIST_WINDOW_WIDTH,
                                                                  playlist->getHeight());
      SkinSelectObject(bigger, biggerCanvas);
      playlist->render(bigger);

      WritePNG("/tmp/playlist-bigger.png", bigger, PLAYLIST_WINDOW_WIDTH, playlist->getHeight());
    }

    /* ---------------------------------------------------------------- */
    /* the song that is over                                              */
    /* ---------------------------------------------------------------- */

    /*
      The song that is over goes back to the beginning by itself, the
      same way the client of windows does it: the player stops and the
      window shows the time of nothing and the place of the song at the
      beginning of the bar.
    */
    /* the song of the test is the last one in the list */
    playback.playFile(playback.getFileCount() - 1);
    Check(playback.isPlaying(), "the song of the test plays");

    /*
      A double click on the sound of the player changes the way it is
      shown.
    */
    {
      SkinState *state = window.getSkin()->getState();
      window.refresh();

      int mode = state->analyserMode;
      window.wndProc(window.hwnd, WM_LBUTTONDBLCLK, 0, (LPARAM)((50 << 16) | 60));
      Check(state->analyserMode == (mode + 2) % 3,
            "a double click on the sound of the player changes the way it is shown");
    }

    /*
      The name of the window says what the player is playing, the same
      way the client of windows writes it in the bar of the title of its
      window.
    */
    window.refresh();
    {
      const std::wstring& caption = window.getCaption();
      Check(caption.find(L"- Winamp") != std::wstring::npos,
            "the name of the window says what the player is playing");
    }

    /*
      The sign that shows if the song is in mono or in stereo, the same
      way the client of windows shows it.
    */
    window.refresh();
    Check(window.getSkin()->getState()->monoStereo == 2,
          "the window shows that the song is in stereo");
    Check(playback.getChannels() == 2,
          "the player knows how many channels the song has");

    /*
      The bar of the place in the song is dragged, and the song goes to
      the place where the mouse let go of it.
    */
    {
      int length = playback.getLength();
      Check(length > 0, "the song has a length");

      int before = playback.getTime();

      /* the bar of the place is at the row 73 to 81 of the window */
      window.wndProc(window.hwnd, WM_LBUTTONDOWN, 0, (LPARAM)((77 << 16) | 40));
      window.wndProc(window.hwnd, WM_MOUSEMOVE, 0, (LPARAM)((77 << 16) | 200));
      window.wndProc(window.hwnd, WM_LBUTTONUP, 0, (LPARAM)((77 << 16) | 200));

      int after = playback.getTime();

      Check(after > before + length / 4,
            "the song goes to the place where the mouse let go of the bar");

      /* the name of the song says where the song goes while it is dragged */
      window.wndProc(window.hwnd, WM_LBUTTONDOWN, 0, (LPARAM)((77 << 16) | 40));
      window.wndProc(window.hwnd, WM_MOUSEMOVE, 0, (LPARAM)((77 << 16) | 120));

      Check(wcsstr(window.getSkin()->getState()->songTitle, L"Seek to") != NULL,
            "the name of the song says where the song goes");

      window.wndProc(window.hwnd, WM_LBUTTONUP, 0, (LPARAM)((77 << 16) | 120));
    }

    /*
      A click on the time of the song changes the time that is gone into
      the time that is left.
    */
    {
      bool timeLeft = window.isTimeLeftMode();

      /* the time of the song is at the row 26 to 39 of the window */
      window.wndProc(window.hwnd, WM_LBUTTONDOWN, 0, (LPARAM)((32 << 16) | 60));
      window.wndProc(window.hwnd, WM_LBUTTONUP, 0, (LPARAM)((32 << 16) | 60));

      Check(window.isTimeLeftMode() != timeLeft,
            "a click on the time of the song changes the way it is shown");

      /* and back again */
      window.wndProc(window.hwnd, WM_LBUTTONDOWN, 0, (LPARAM)((32 << 16) | 60));
      window.wndProc(window.hwnd, WM_LBUTTONUP, 0, (LPARAM)((32 << 16) | 60));

      Check(window.isTimeLeftMode() == timeLeft,
            "a click on the time of the song changes the way it is shown back");
    }

    /*
      The items of the menu of the player make the sound of the player
      louder and quieter.
    */
    {
      playback.setVolume(128);

      window.volumeUp();
      Check(playback.getVolume() == 132,
            "the sound goes louder with the item of the menu");

      window.volumeDown();
      window.volumeDown();
      Check(playback.getVolume() == 124,
            "the sound goes quieter with the item of the menu");

      /* the sound does not go past the ends of it */
      playback.setVolume(255);
      window.volumeUp();
      Check(playback.getVolume() == 255,
            "the sound does not go louder than the end");

      playback.setVolume(0);
      window.volumeDown();
      Check(playback.getVolume() == 0,
            "the sound does not go quieter than the start");
    }

    /*
      The wheel of the mouse makes the sound of the player louder or
      quieter.
    */
    {
      /* the sound is put in the middle, so that it can go both ways */
      playback.setVolume(128);
      int volume = playback.getVolume();

      /* one notch of the wheel up */
      window.wndProc(window.hwnd, WM_MOUSEWHEEL, (WPARAM)(120 << 16), 0);
      Check(playback.getVolume() == volume + 4,
            "the wheel of the mouse makes the sound of the player louder");

      /* and down again */
      window.wndProc(window.hwnd, WM_MOUSEWHEEL, (WPARAM)(((unsigned short)(-120)) << 16), 0);
      Check(playback.getVolume() == volume,
            "the wheel of the mouse makes the sound of the player quieter");

      /*
        The wheel of the mouse does not make the sound of the player
        louder when the switch of it is on.
      */
      window.getSkin()->getState()->noMouseWheel = 1;

      window.wndProc(window.hwnd, WM_MOUSEWHEEL, (WPARAM)(120 << 16), 0);
      Check(playback.getVolume() == volume,
            "the wheel of the mouse does not make the sound louder when the switch of it is on");

      window.getSkin()->getState()->noMouseWheel = 0;
    }

    /*
      The place of the song in the list of the songs is shown with the
      name of it, when the
      option of it is on.
    */
    {
      wchar_t before[512];
      wcscpy(before, window.getSkin()->getState()->songTitle);

      window.getSkin()->getState()->showSongNumber = true;
      window.refresh();

      Check(window.getSkin()->getState()->songNumber > 0,
            "the player knows the place of the song in the list");

      window.getSkin()->getState()->showSongNumber = false;
      window.refresh();

      Check(wcscmp(before, window.getSkin()->getState()->songTitle) == 0,
            "the name of the song is the name of it");
    }

    /*
      The little light in the corner of the window opens the window that
      says what this player is.
    */
    {
      int before = window.actionCount;

      window.wndProc(window.hwnd, WM_LBUTTONDOWN, 0, (LPARAM)((95 << 16) | 258));
      window.wndProc(window.hwnd, WM_LBUTTONUP, 0, (LPARAM)((95 << 16) | 258));

      Check(window.actionCount == before + 1 &&
            window.lastAction == SkinWindow::ACTION_ABOUT,
            "a click on the little light opens the window of the player");
    }

    /*
      The close button with the shift key held down hides the window and
      the player keeps playing.
    */
    {
      Check(!window.isHidden(), "the window of the player is on the screen");

      /* the keys of the keyboard that are held down come with the
         message of the mouse */
      window.wndProc(window.hwnd, WM_LBUTTONDOWN, MK_SHIFT, (LPARAM)((8 << 16) | 268));
      window.wndProc(window.hwnd, WM_LBUTTONUP, MK_SHIFT, (LPARAM)((8 << 16) | 268));

      Check(window.isHidden(),
            "the close button with the shift key hides the window");

      window.setHidden(false);
      Check(!window.isHidden(), "the window of the player comes back");
    }

    usleep(3200000);
    playback.songEnded();
    window.refresh();

    Check(!playback.isPlaying(), "the player stops when the song is over");

    SkinState *state = window.getSkin()->getState();
    Check(state->minutes == 0 && state->seconds == 0,
          "the window shows no time when the song is over");
    Check(state->position == 0,
          "the window shows the beginning of the song when the song is over");

    /* ---------------------------------------------------------------- */
    /* the window of the player twice the size                            */
    /* ---------------------------------------------------------------- */

    Check(window.getWidth() == SKIN_WINDOW_WIDTH,
          "the window of the player has the size of the client of windows");

    window.setDoubleSize(true);

    Check(window.getWidth() == SKIN_WINDOW_WIDTH * 2 &&
          window.getHeight() == SKIN_WINDOW_HEIGHT * 2,
          "the window of the player is made twice the size");

    /*
      The mouse of the player is put in the coordinates of the skin, so
      that the controls of the skin work the same way in the two sizes.
    */
    window.wndProc(window.hwnd, WM_LBUTTONDOWN, 0, (LPARAM)((192 << 16) | 100));
    Check(window.getSkin()->getPressedButton() == SKIN_BUTTON_PLAY,
          "the mouse of the player works in the window that is twice the size");
    window.wndProc(window.hwnd, WM_LBUTTONUP, 0, (LPARAM)((192 << 16) | 100));

    window.setDoubleSize(false);
    Check(window.getWidth() == SKIN_WINDOW_WIDTH,
          "the window of the player comes back to the size of the client");

    /* ---------------------------------------------------------------- */
    /* the menu of the player                                             */
    /* ---------------------------------------------------------------- */

    /*
      The menu of the player has the shape the one of the client of
      windows has: the files that are played, the windows of the player,
      the options of it and the songs of the list are in menus of their
      own.
    */
    NSMenu *menu = SkinCreatePlayerMenu(&window);
    Check(menu.itemArray.count >= 6,
          "the menu of the player has the things that are done the most in it");
    Check([[menu.itemArray[0] title] isEqualToString:@"About Winamp…"],
          "the menu of the player says what the player is");

    bool hasPlay = false;
    bool hasWindows = false;
    bool hasOptions = false;
    bool hasPlayback = false;
    bool hasPlaylist = false;

    for (NSMenuItem *item in menu.itemArray)
    {
      if ([item.title isEqualToString:@"Play"]) hasPlay = true;
      if ([item.title isEqualToString:@"Windows"]) hasWindows = true;
      if ([item.title isEqualToString:@"Options"]) hasOptions = true;
      if ([item.title isEqualToString:@"Playback"]) hasPlayback = true;
      if ([item.title isEqualToString:@"Playlist"]) hasPlaylist = true;
    }

    Check(hasPlay, "the menu of the player opens the files");
    Check(hasWindows, "the menu of the player opens the windows of the player");
    Check(hasOptions, "the menu of the player has the options of the player");
    Check(hasPlayback, "the menu of the player has the songs of the player");
    Check(hasPlaylist, "the menu of the player has the list of the songs");

    /* the songs of the player are in a menu of their own */
    {
      NSMenu *playbackMenu = nil;
      for (NSMenuItem *item in menu.itemArray)
      {
        if ([item.title isEqualToString:@"Playback"])
          playbackMenu = item.submenu;
      }

      Check(playbackMenu != nil, "the songs of the player are in a menu of their own");

      bool hasStopAfter = false;
      bool hasTenTracks = false;
      for (NSMenuItem *item in playbackMenu.itemArray)
      {
        if ([item.title isEqualToString:@"Stop After Current"]) hasStopAfter = true;
        if ([item.title isEqualToString:@"10 Tracks Forward"]) hasTenTracks = true;
      }

      Check(hasStopAfter, "the songs of the player can stop after the song that plays");
      Check(hasTenTracks, "the songs of the player can go ten songs away");
    }

    /* the menu of the list of the songs */
    NSMenu *listMenu = SkinCreatePlaylistMenu(playlist);
    Check(listMenu.itemArray.count >= 6,
          "the menu of the list has the things that are done with it");

    /* ---------------------------------------------------------------- */
    /* the menus of the right button of the mouse                        */
    /* ---------------------------------------------------------------- */

    /*
      Every part of the window of the player has a menu of its own, the
      same way the client of windows has one for every part of it.
    */
    {
      NSMenu *timeMenu = SkinCreateTimeMenu(&window);
      Check(timeMenu.itemArray.count == 2,
            "the time of the song has a menu of its own");

      NSMenu *visualMenu = SkinCreateVisualisationMenu(NULL);
      Check(visualMenu.itemArray.count == 3,
            "the sound of the player has a menu of its own");

      NSMenu *buttonMenu = SkinCreateButtonMenu(&window, 3);
      Check(buttonMenu.itemArray.count >= 1,
            "the buttons of the transport have a menu of their own");

      NSMenu *ejectMenu = SkinCreateEjectMenu();
      Check(ejectMenu.itemArray.count >= 1,
            "the button that opens the files has a menu of its own");

      NSMenu *shuffleMenu = SkinCreateShuffleMenu(&window);
      Check(shuffleMenu.itemArray.count == 1,
            "the switch of the shuffle has a menu of its own");

      NSMenu *repeatMenu = SkinCreateRepeatMenu(&window);
      Check(repeatMenu.itemArray.count == 2,
            "the switch of the repeat has a menu of its own");

      NSMenu *equalizerMenu = SkinCreateEqualizerButtonMenu(&window);
      Check(equalizerMenu.itemArray.count == 1,
            "the button of the equalizer has a menu of its own");

      NSMenu *playlistButtonMenu = SkinCreatePlaylistButtonMenu(&window);
      Check(playlistButtonMenu.itemArray.count == 1,
            "the button of the list of the songs has a menu of its own");
    }

    /*
      The right button of the mouse opens the menu that belongs to the
      place of the window that it is on.
    */
    {
      NSMenu *menu = window.rightMenuAt(50, 32);
      Check([menu.itemArray[0] title] != nil, "the time of the song opens a menu");

      NSMenu *visual = window.rightMenuAt(50, 50);
      bool hasSpectrum = false;
      for (NSMenuItem *item in visual.itemArray)
      {
        if ([item.title isEqualToString:@"Spectrum Analyser"]) hasSpectrum = true;
      }
      Check(hasSpectrum, "the sound of the player opens a menu");

      NSMenu *shuffle = window.rightMenuAt(180, 95);
      Check([shuffle.itemArray[0] title] != nil, "the switch of the shuffle opens a menu");
    }

    /* ---------------------------------------------------------------- */
    /* the keys of the keyboard                                           */
    /* ---------------------------------------------------------------- */

    /*
      The control key with a letter does its work.  The keys that are held down come with
      the message of the key.
    */
    {
      LPARAM control = (LPARAM)(((DWORD)KEY_MOD_CONTROL) << 16);

      bool timeLeft = window.isTimeLeftMode();
      window.wndProc(window.hwnd, WM_CHAR, 'T', control);
      Check(window.isTimeLeftMode() != timeLeft,
            "the control key with t changes the time of the song");

      bool alwaysOnTop = window.isAlwaysOnTop();
      window.wndProc(window.hwnd, WM_CHAR, 'A', control);
      Check(window.isAlwaysOnTop() != alwaysOnTop,
            "the control key with a changes the window that is in front");

      bool doubleSize = window.isDoubleSize();
      window.wndProc(window.hwnd, WM_CHAR, 'D', control);
      Check(window.isDoubleSize() != doubleSize,
            "the control key with d changes the size of the window");

      /* the list of the songs */
      list->selectNone();
      list->select(0, false);

      playlist->wndProc(playlist->hwnd, WM_CHAR, 'A', control);
      Check(list->getSelectedCount() == list->getCount(),
            "the control key with a chooses all the songs of the list");

      playlist->wndProc(playlist->hwnd, WM_CHAR, 'I', control);
      Check(list->getSelectedCount() == 0,
            "the control key with i lets go of all the songs of the list");
    }

    /*
      The window of the player is in front or it is not, the bar of its
      title is drawn in another way then.
    */
    {
      window.wndProc(window.hwnd, WM_ACTIVATE, 0, 0);
      Check(window.getSkin()->getState()->active == 0,
            "the window of the player goes back");

      window.wndProc(window.hwnd, WM_ACTIVATE, 1, 0);
      Check(window.getSkin()->getState()->active == 1,
            "the window of the player comes to the front");
    }

    /*
      The secret word of the client of windows is written in the window
      of the player, the bar of its title is drawn in another way then.
    */
    if (hasKeyboard)
    {
      Check(window.getSkin()->getState()->egg == 0,
            "the bar of the title of the window is the usual one");

      const wchar_t *secret = L"NULLSOFT";
      for (size_t i = 0; secret[i]; i++)
        window.wndProc(window.hwnd, WM_CHAR, secret[i], 0);

      Check(window.getSkin()->getState()->egg == 1,
            "the secret word of the client of windows is written in the window");

      for (size_t i = 0; secret[i]; i++)
        window.wndProc(window.hwnd, WM_CHAR, secret[i], 0);

      Check(window.getSkin()->getState()->egg == 0,
            "the secret word of the client of windows is written in the window again");
    }
    else
    {
      printf("skip: the session has no active application, the secret word is not written\n");
    }

    /* ---------------------------------------------------------------- */
    /* the window of the player rolls up into a bar                       */
    /* ---------------------------------------------------------------- */

    window.toggleShade();
    Check(window.getSkin()->isShaded(),
          "the window of the player rolls up into a bar");

    window.toggleShade();
    Check(!window.getSkin()->isShaded(),
          "the window of the player comes back from the bar");

    /*
      A double click on the bar of the title rolls the window up, the
      same way the client of windows does it.
    */
    window.wndProc(window.hwnd, WM_LBUTTONDBLCLK, 0, (LPARAM)((7 << 16) | 100));
    Check(window.getSkin()->isShaded(),
          "a double click on the bar of the title rolls the window up");

    /*
      A double click on a window that is rolled up unrolls it again, the
      same way the client of windows does it.
    */
    window.wndProc(window.hwnd, WM_LBUTTONDBLCLK, 0, (LPARAM)((7 << 16) | 100));
    Check(!window.getSkin()->isShaded(),
          "a double click on a window that is rolled up unrolls it");

    /* the window comes back the way it comes back from the client of
       windows: with the button of the bar of the title */
    window.toggleShade();
    Check(window.getSkin()->isShaded(),
          "the window of the player rolls up into a bar again");

    window.toggleShade();
    Check(!window.getSkin()->isShaded(),
          "the window of the player comes back from the bar");

    /* ---------------------------------------------------------------- */
    /* the windows of the player are put against each other                */
    /* ---------------------------------------------------------------- */

    {
      /* the windows of the player that are open come under the window */
      window.closeEqualizer();
      window.closePlaylist();
      window.openEqualizer();
      window.openPlaylist();

      int mainX, mainY;
      window.getPosition(&mainX, &mainY);

      int equalizerX, equalizerY;
      equalizer->getPosition(&equalizerX, &equalizerY);

      int playlistX, playlistY;
      playlist->getPosition(&playlistX, &playlistY);

      Check(equalizerY == mainY + window.getHeight(),
            "the window of the equalizer comes under the window of the player");
      Check(playlistY == equalizerY + equalizer->getHeight(),
            "the window of the list of the songs comes under the window of the equalizer");

      /*
        A window that is rolled up into a bar is as high as a bar, so the
        windows that are put against it come closer to it.
      */
      window.toggleShade();

      equalizer->getPosition(&equalizerX, &equalizerY);
      playlist->getPosition(&playlistX, &playlistY);

      Check(equalizerY == mainY + window.getHeight(),
            "the window of the equalizer comes under the window of the player that is rolled up");
      Check(playlistY == equalizerY + equalizer->getHeight(),
            "the window of the list of the songs comes under the equalizer that is rolled up");

      /* the window of the player comes back the size it was */
      window.toggleShade();

      equalizer->getPosition(&equalizerX, &equalizerY);
      playlist->getPosition(&playlistX, &playlistY);

      Check(equalizerY == mainY + window.getHeight(),
            "the window of the equalizer comes under the window of the player again");
      Check(playlistY == equalizerY + equalizer->getHeight(),
            "the window of the list of the songs comes under the equalizer again");

      /* a window that is rolled up into a bar is as high as a bar */
      equalizer->toggleShade();

      playlist->getPosition(&playlistX, &playlistY);
      Check(playlistY == equalizerY + equalizer->getHeight(),
            "the window of the list of the songs comes under the equalizer that is rolled up");

      equalizer->toggleShade();
    }

    /* ---------------------------------------------------------------- */
    /* the windows that are put against a window come along with it       */
    /* ---------------------------------------------------------------- */

    {
      window.closeEqualizer();
      window.closePlaylist();
      window.openEqualizer();
      window.openPlaylist();

      int mainX, mainY;
      window.getPosition(&mainX, &mainY);

      int equalizerX, equalizerY;
      equalizer->getPosition(&equalizerX, &equalizerY);

      int playlistX, playlistY;
      playlist->getPosition(&playlistX, &playlistY);

      /*
        The window of the player is moved down by as much as the windows
        that are put against it are high.  The windows that come along
        are looked for with the places they had before the move: a window
        that is moved while they are looked for is found again under the
        place it had, and the windows are moved for ever.
      */
      int x = mainX;
      int y = mainY + equalizer->getHeight() + playlist->getHeight();

      /* the key of the shift turns the putting together off */
      window.snapWindow(window.hwnd, &x, &y, window.getWidth(), window.getHeight(), true);

      int movedEqualizerX, movedEqualizerY;
      equalizer->getPosition(&movedEqualizerX, &movedEqualizerY);

      int movedPlaylistX, movedPlaylistY;
      playlist->getPosition(&movedPlaylistX, &movedPlaylistY);

      Check(movedEqualizerY == equalizerY + (y - mainY),
            "the window of the equalizer comes along with the window of the player");
      Check(movedPlaylistY == playlistY + (y - mainY),
            "the window of the list of the songs comes along with the window of the player");

      /* two windows that are put against the same one both come along */
      window.closeEqualizer();
      window.closePlaylist();
      window.openEqualizer();
      window.openPlaylist();

      window.getPosition(&mainX, &mainY);

      equalizer->setPosition(mainX, mainY + window.getHeight());
      playlist->setPosition(mainX + 200, mainY + window.getHeight());

      equalizer->getPosition(&equalizerX, &equalizerY);
      playlist->getPosition(&playlistX, &playlistY);

      x = mainX + 40;
      y = mainY + 60;

      window.snapWindow(window.hwnd, &x, &y, window.getWidth(), window.getHeight(), true);

      equalizer->getPosition(&movedEqualizerX, &movedEqualizerY);
      playlist->getPosition(&movedPlaylistX, &movedPlaylistY);

      Check(movedEqualizerY == equalizerY + 60 && movedEqualizerX == equalizerX + 40,
            "the window of the equalizer that is beside the other one comes along");
      Check(movedPlaylistY == playlistY + 60 && movedPlaylistX == playlistX + 40,
            "the window of the list that is beside the other one comes along");

      /* the windows are put back the way they were */
      window.closeEqualizer();
      window.closePlaylist();
      window.openEqualizer();
      window.openPlaylist();
    }

    /* ---------------------------------------------------------------- */
    /* the windows of the player roll up into bars                        */
    /* ---------------------------------------------------------------- */

    playlist->toggleShade();
    Check(playlist->isShaded(),
          "the window of the list rolls up into a bar");
    Check(playlist->getHeight() == PLAYLIST_SHADE_HEIGHT,
          "the window of the list is as high as a bar when it is rolled up");

    /* the name of the song is on the bar */
    {
      SkinDCHandle barPicture = SkinCreateCompatibleDC(0);
      SkinBitmapHandle barCanvas = SkinCreateCompatibleBitmap(barPicture, PLAYLIST_WINDOW_WIDTH,
                                                              PLAYLIST_SHADE_HEIGHT);
      SkinSelectObject(barPicture, barCanvas);
      playlist->render(barPicture);

      Check(CountGreenPixels(barPicture, 4, 0, PLAYLIST_WINDOW_WIDTH - 29, PLAYLIST_SHADE_HEIGHT) > 0,
            "the name of the song is on the bar of the window of the list");

      Check(CountTransparentPixels(barPicture, PLAYLIST_WINDOW_WIDTH, PLAYLIST_SHADE_HEIGHT) == 0,
            "the bar of the window of the list is opaque");
    }

    playlist->toggleShade();
    Check(!playlist->isShaded(),
          "the window of the list comes back from the bar");

    equalizer->toggleShade();
    Check(equalizer->isShaded(),
          "the window of the equalizer rolls up into a bar");
    /*
      A window that is twice the size is twice as big.
    */
    int expectedHeight = EQUALIZER_SHADE_HEIGHT * (window.isDoubleSize() ? 2 : 1);
    Check(equalizer->getHeight() == expectedHeight,
          "the window of the equalizer is as high as a bar when it is rolled up");

    equalizer->toggleShade();
    Check(!equalizer->isShaded(),
          "the window of the equalizer comes back from the bar");

    /* ---------------------------------------------------------------- */
    /* the things that are done with the songs of the list                 */
    /* ---------------------------------------------------------------- */

    {
      Playlist *songs = playback.getPlaylist();
      songs->clear();

      /* two songs in the list */
      const wchar_t *first = L"/tmp/winamp-playlist-test-one.mp3";
      const wchar_t *second = L"/tmp/winamp-playlist-test-two.mp3";

      songs->addFile(first);
      songs->addFile(second);
      songs->setInfo(0, L"The First Song", 100);
      songs->setInfo(1, L"The Second Song", 200);

      /* the names of the songs are read out of their files again */
      songs->select(0, true);
      songs->select(1, false);

      playlist->rebuildTitles();

      /*
        The name of the song that is chosen comes out of the file of it,
        and it is the name of the file when the file has no tags in it.
        The name of the song that is not chosen is left as it is.
      */
      Check(wcscmp(songs->getTitle(0), L"The First Song") == 0,
            "the name of the song that is not chosen is left as it is");
      Check(wcscmp(songs->getTitle(1), L"winamp-playlist-test-two") == 0,
            "the names of the songs are read out of their files again");

      /* the list is written as a page of the system */
      const wchar_t *html = L"/tmp/winamp-playlist-test.html";
      Check(playlist->saveAsHtml(html),
            "the list of the songs is written as a page of the system");

      FILE *file = fopen("/tmp/winamp-playlist-test.html", "rb");
      bool hasFirst = false;
      bool hasSecond = false;
      if (file)
      {
        char text[8192];
        size_t length = fread(text, 1, sizeof(text) - 1, file);
        text[length] = 0;
        fclose(file);

        hasFirst = strstr(text, "The First Song") != NULL;
        hasSecond = strstr(text, "winamp-playlist-test-two") != NULL;
      }

      Check(hasFirst, "the page of the list has the name of the first song in it");
      Check(hasSecond, "the page of the list has the name of the second song in it");

      unlink("/tmp/winamp-playlist-test.html");

      /*
        The file of a song of the list is changed, and the name of the
        song comes out of the new file.
      */
      playlist->setEntryFile(0, L"/tmp/winamp-playlist-test-three.mp3", NULL, -1);
      Check(wcscmp(songs->getFile(0), L"/tmp/winamp-playlist-test-three.mp3") == 0,
            "the file of a song of the list is changed");
      Check(wcscmp(songs->getTitle(0), L"winamp-playlist-test-three") == 0,
            "the name of the song comes out of the new file");

      songs->clear();
    }

    /* ---------------------------------------------------------------- */
    /* the browser of the skins                                           */
    /* ---------------------------------------------------------------- */

    /*
      The skins that are in a directory are looked for.
    */
    {
      /* a directory with two skins in it */
      const char *root = "/tmp/winamp-skins-test";
      mkdir(root, 0755);

      std::string first = std::string(root) + "/the first skin";
      mkdir(first.c_str(), 0755);

      std::string second = std::string(root) + "/the second skin";
      mkdir(second.c_str(), 0755);

      /* a directory that is not a skin */
      std::string empty = std::string(root) + "/not a skin";
      mkdir(empty.c_str(), 0755);

      /* the bitmap of the window of the player is in the two skins */
      FILE *bitmap = fopen((first + "/main.bmp").c_str(), "wb");
      if (bitmap)
      {
        fputs("not really a bitmap", bitmap);
        fclose(bitmap);
      }

      bitmap = fopen((second + "/MAIN.BMP").c_str(), "wb");
      if (bitmap)
      {
        fputs("not really a bitmap", bitmap);
        fclose(bitmap);
      }

      /* the information of the skin is in a file of its own */
      bitmap = fopen((second + "/skininfo.xml").c_str(), "wb");
      if (bitmap)
      {
        fputs("<skininfo><name>The Second Skin</name><author>Someone</author>"
              "<version>1.0</version><comment>A skin of the test</comment></skininfo>",
              bitmap);
        fclose(bitmap);
      }

      std::wstring wide;
      for (const char *at = root; *at; at++)
        wide += (wchar_t)(unsigned char)*at;

      std::vector<SkinInfo> skins = SkinList(wide.c_str());

      Check(skins.size() == 2,
            "the skins that are in a directory are found");

      bool foundFirst = false;
      bool foundSecond = false;
      for (size_t i = 0; i < skins.size(); i++)
      {
        if (skins[i].name == "the first skin")
          foundFirst = true;
        if (skins[i].name == "The Second Skin")
        {
          foundSecond = true;

          /* the information of the skin is read out of the file of it */
          Check(skins[i].author == "Someone",
                "the one who made the skin is read out of the file of the skin");
          Check(skins[i].version == "1.0",
                "the version of the skin is read out of the file of the skin");
          Check(skins[i].comment == "A skin of the test",
                "what is written about the skin is read out of the file of the skin");
        }
      }

      Check(foundFirst,
            "the skin that has no file of information is found by its name");
      Check(foundSecond,
            "the skin that has a file of information is found by the name in it");

      /* the list is put in order by the name of the skins */
      Check(skins.size() == 2 && strcasecmp(skins[0].name.c_str(), skins[1].name.c_str()) < 0,
            "the list of the skins is put in order by the name of them");

      /* a directory that has no skins in it has none */
      std::wstring nothing;
      for (const char *at = empty.c_str(); *at; at++)
        nothing += (wchar_t)(unsigned char)*at;

      Check(SkinList(nothing.c_str()).empty(),
            "a directory that has no skins in it has none");

      /* the skins are taken out again */
      unlink((first + "/main.bmp").c_str());
      unlink((second + "/MAIN.BMP").c_str());
      unlink((second + "/skininfo.xml").c_str());
      rmdir(first.c_str());
      rmdir(second.c_str());
      rmdir(empty.c_str());
      rmdir(root);
    }

    /*
      The list of the songs is brought to the song that plays, the same
      way the client of windows brings it there.
    */
    {
      list->clear();
      for (int i = 0; i < 10; i++)
      {
        wchar_t name[64];
        swprintf(name, 64, L"Song %d", i);
        list->addFile(L"/Music/a song.mp3");
        list->setInfo(i, name, 100);
      }

      /* the window of the list shows four songs when it has the size of the client of windows */
      playlist->setSize(PLAYLIST_WINDOW_WIDTH, PLAYLIST_WINDOW_HEIGHT);

      playlist->setOffset(0);
      playlist->scrollToSong(7);

      /* a song that is not in sight comes to the middle of the list */
      Check(playlist->getOffset() == 5,
            "the list of the songs is brought to the song that plays");

      playlist->scrollToSong(1);
      Check(playlist->getOffset() == 0,
            "the list of the songs is brought back to the song that plays");

      /* a song that is in sight leaves the list alone */
      playlist->setOffset(0);
      playlist->scrollToSong(2);
      Check(playlist->getOffset() == 0,
            "the list of the songs is not moved when the song is in sight");
    }

    /*
      The songs that are taken out of the disk go to the bin of the trash
      of the system when the switch of it is on.
    */
    {
      const char *path = "/tmp/winamp-the-song-that-is-taken-out.mp3";

      FILE *file = fopen(path, "wb");
      Check(file != NULL, "the song that is taken out of the disk is made");
      if (file)
      {
        fwrite("RIFF", 1, 4, file);
        fclose(file);
      }

      list->clear();
      list->addFile(L"/tmp/winamp-the-song-that-is-taken-out.mp3");
      list->select(0, false);

      playback.setRecycleBin(true);
      playlist->removeFilesFromDisk();

      Check(access(path, F_OK) != 0,
            "the song that is taken out of the disk is not there any more");
      Check(list->getCount() == 0,
            "the song that is taken out of the disk is not in the list any more");

      /* the song is in the bin of the trash of the system */
      const char *home = getenv("HOME");
      std::string trash = home ? home : "";
      trash += "/.Trash/winamp-the-song-that-is-taken-out.mp3";

      Check(access(trash.c_str(), F_OK) == 0,
            "the song that is taken out of the disk is in the bin of the trash");

      /* the bin of the trash is emptied of it, for the test leaves nothing */
      remove(trash.c_str());

      playback.setRecycleBin(false);
    }

    printf("%s\n", g_failures ? "FAIL" : "OK");
    return g_failures ? 1 : 0;
  }
}
