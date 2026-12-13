/*
  Checks that the files that are dropped on the window of the list of the
  songs go into the list at the place of the drop.

  The test drops a song on the window of the list of the songs, the same
  way as the window server does it, and watches what the player does
  with it: the song goes into the list at the place of the drop, and the
  song that plays stays the same song.
*/

#include <bfc/std_math.h>

#define ThreadID CarbonThreadID
#import <AppKit/AppKit.h>
#undef ThreadID

#undef MAX
#undef MIN
#undef ABS

#include <precomp.h>
#include <api/wnd/api_window.h>
#include <bfc/wasabi_std_wnd.h>

#include <stdio.h>
#include <string.h>
#include <wchar.h>

#include <unistd.h>

#include "../Src/Winamp/skin/skin_window.h"
#include "../Src/Winamp/skin/skin_playlist_window.h"

#include "mockdrag.h"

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
  The place of the drop on the screen, for the place in the window of
  the list of the songs that the drop is on.
*/
static NSPoint DropPoint(NSView *view, int clientY)
{
  NSPoint inView = NSMakePoint(20, view.bounds.size.height - clientY);
  NSPoint inWindow = [view convertPoint:inView toView:nil];

  NSWindow *window = [view window];
  return window ? [window convertPointToScreen:inWindow] : inWindow;
}

/*
  Drops the file on the view, the same way as the window server does it.
*/
static bool Drop(NSView *view, const char *file, int clientY)
{
  NSPasteboard *pasteboard = [NSPasteboard pasteboardWithUniqueName];
  [pasteboard clearContents];
  NSString *path = [NSString stringWithUTF8String:file];
  if (!path)
    return false;
  [pasteboard writeObjects:@[ [NSURL fileURLWithPath:path] ]];

  MockDrag *drag = [[MockDrag alloc] init];
  [drag setPasteboard:pasteboard];
  [drag setLocation:DropPoint(view, clientY)];

  return [view performDragOperation:drag];
}

int main(int argc, char **argv)
{
  const char *skin = (argc > 1 ? argv[1] : ".");
  const char *plugins = (argc > 2 ? argv[2] : "plugins");
  const char *first = (argc > 3 ? argv[3] : "/tmp/winamp-playlist-drop-first.wav");
  const char *second = (argc > 4 ? argv[4] : "/tmp/winamp-playlist-drop-second.wav");
  const char *third = (argc > 5 ? argv[5] : "/tmp/winamp-playlist-drop-third.wav");
  const char *dropped = (argc > 6 ? argv[6] : "/tmp/winamp-playlist-drop-new.wav");

  @autoreleasepool
  {
    if (!WriteWave(first, 3000, 44100) || !WriteWave(second, 3000, 44100) ||
        !WriteWave(third, 3000, 44100) || !WriteWave(dropped, 3000, 44100))
    {
      printf("FAIL: cannot make the songs of the test\n");
      return 1;
    }

    NSApplication *app = [NSApplication sharedApplication];
    [app setActivationPolicy:NSApplicationActivationPolicyRegular];
    [app finishLaunching];

    wchar_t wideSkin[1024];
    wchar_t widePlugins[1024];

    size_t at = 0;
    for (; skin[at] && at < 1023; at++) wideSkin[at] = (wchar_t)(unsigned char)skin[at];
    wideSkin[at] = 0;

    at = 0;
    for (; plugins[at] && at < 1023; at++) widePlugins[at] = (wchar_t)(unsigned char)plugins[at];
    widePlugins[at] = 0;

    SkinWindow window;
    if (!window.create(wideSkin, wideSkin))
    {
      printf("FAIL: cannot make the window of the player\n");
      return 1;
    }

    Playback playback;
    playback.setPluginDirectory(widePlugins);
    window.setPlayback(&playback);

    /* the window of the list of the songs is opened */
    window.openPlaylist();

    SkinPlaylistWindow *playlistWindow = window.getPlaylistWindow();
    if (!playlistWindow || !playlistWindow->hwnd)
    {
      printf("FAIL: the window of the list of the songs is not there\n");
      return 1;
    }

    NSWindow *nswin = (__bridge NSWindow *)playlistWindow->hwnd;
    NSView *view = nswin.contentView;
    if (!view)
    {
      printf("FAIL: the window of the list of the songs has no view\n");
      return 1;
    }

    /* three songs go into the list of the songs */
    const wchar_t *names[3];
    wchar_t wideFirst[1024];
    wchar_t wideSecond[1024];
    wchar_t wideThird[1024];
    wchar_t wideDropped[1024];

    at = 0;
    for (; first[at] && at < 1023; at++) wideFirst[at] = (wchar_t)(unsigned char)first[at];
    wideFirst[at] = 0;

    at = 0;
    for (; second[at] && at < 1023; at++) wideSecond[at] = (wchar_t)(unsigned char)second[at];
    wideSecond[at] = 0;

    at = 0;
    for (; third[at] && at < 1023; at++) wideThird[at] = (wchar_t)(unsigned char)third[at];
    wideThird[at] = 0;

    at = 0;
    for (; dropped[at] && at < 1023; at++) wideDropped[at] = (wchar_t)(unsigned char)dropped[at];
    wideDropped[at] = 0;

    names[0] = wideFirst;
    names[1] = wideSecond;
    names[2] = wideThird;

    playback.addFiles(names, 3);

    Check(playback.getFileCount() == 3, "the list of the songs has three songs");

    /* the third song plays */
    playback.playFile(2);
    Check(playback.getFileCount() == 3, "the list of the songs still has three songs");

    /*
      The song is dropped on the first row of the list of the songs, so
      it goes in front of the songs that are in the list.
    */
    if (!Drop(view, dropped, 23))
    {
      printf("FAIL: the window of the list of the songs does not take the drop\n");
      return 1;
    }

    Check(playback.getFileCount() == 4, "the song that was dropped is in the list of the songs");

    if (playback.getFileCount() == 4)
    {
      const wchar_t *at0 = playback.getFile(0);
      Check(at0 && wcscmp(at0, wideDropped) == 0,
            "the song that was dropped is the first song of the list");

      const wchar_t *at1 = playback.getFile(1);
      Check(at1 && wcscmp(at1, wideFirst) == 0,
            "the songs that were in the list keep their place");

      const wchar_t *at3 = playback.getFile(3);
      Check(at3 && wcscmp(at3, wideThird) == 0,
            "the song that played is still the last song of the list");
    }

    /* the song that plays is still the same song */
    Check(playback.getPlaylist()->getCurrent() == 3,
          "the song that plays is still the same song");

    /*
      The song is dropped under the list of the songs, so it goes to the
      end of the list.
    */
    int height = (int)view.bounds.size.height;
    if (!Drop(view, second, height - 4))
    {
      printf("FAIL: the window of the list of the songs does not take the second drop\n");
      return 1;
    }

    Check(playback.getFileCount() == 5, "the song that was dropped is in the list of the songs");

    if (playback.getFileCount() == 5)
    {
      const wchar_t *last = playback.getFile(4);
      Check(last && wcscmp(last, wideSecond) == 0,
            "the song that was dropped is the last song of the list");
    }

    printf("%s\n", g_failures ? "FAIL" : "OK");
    return g_failures ? 1 : 0;
  }
}
