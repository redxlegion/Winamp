/*
  Checks the settings of the player.

  The client of windows keeps the settings of the player in a file of
  text, and the port does the same: the settings are written into the
  file when the player ends and read out of it when it starts.
*/

#include <stdio.h>
#include <string.h>
#include <wchar.h>

#include <unistd.h>

#include <bfc/wasabi_std_wnd.h>
#include <api/wnd/api_window.h>

/*
  AppKit drags in the Carbon scheduler header, which typedefs ThreadID.
  The api layer has a class of the same name, so the Carbon one is
  renamed while the AppKit headers are read.
*/
#define ThreadID CarbonThreadID
#import <AppKit/AppKit.h>
#undef ThreadID

/*
  Foundation defines MIN/MAX/ABS as macros; the bfc headers define
  function templates with the same names.  The bfc headers have been
  parsed already, so the macros can be dropped safely.
*/
#undef MIN
#undef MAX
#undef ABS

#include "../Src/Winamp/config/config.h"
#include "../Src/Winamp/config/settings.h"
#include "../Src/Winamp/skin/skin_window.h"
#include "../Src/Winamp/playback/playback.h"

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

/* the file of the settings of the test */
static const wchar_t *TEST_FILE = L"/tmp/winamp-settings-test.ini";

int main(int argc, char **argv)
{
  @autoreleasepool
  {
    const char *skin = (argc > 1 ? argv[1] : ".");

    unlink("/tmp/winamp-settings-test.ini");

    /* the file of the settings of the test is the one of the test */
    Config::setPath(TEST_FILE);

    /* ---------------------------------------------------------------- */
    /* the file of the settings                                         */
    /* ---------------------------------------------------------------- */

    {
      Config config;

      config.setInt("Winamp", "volume", 123);
      config.setBool("Winamp", "shuffle", true);
      config.setString("Winamp", "skin", L"/tmp/a skin with a name in it");

      Check(config.save(), "the file of the settings is written");

      Config read;
      Check(read.open(), "the file of the settings is read");

      Check(read.getInt("Winamp", "volume", 0) == 123,
            "the number of a setting comes back");
      Check(read.getBool("Winamp", "shuffle", false),
            "the switch of a setting comes back");

      wchar_t text[1024];
      read.getString("Winamp", "skin", text, 1024, L"");
      Check(wcscmp(text, L"/tmp/a skin with a name in it") == 0,
            "the text of a setting comes back");

      /* the settings that are not in the file keep the value they have */
      Check(read.getInt("Winamp", "balance", 7) == 7,
            "the setting that is not in the file keeps its value");
    }

    /* ---------------------------------------------------------------- */
    /* the settings of the player                                       */
    /* ---------------------------------------------------------------- */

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

      /* the player puts its settings into the file */
      window.getSkin()->getState()->volume = 77;
      window.getSkin()->getState()->balance = -33;
      window.getSkin()->getState()->shuffle = 1;
      window.getSkin()->getState()->repeat = 1;

      playback.getEqualizer()->setEnabled(true);
      playback.getEqualizer()->setBand(0, 50);
      playback.getEqualizer()->setBand(3, 12);

      window.getSkin()->getState()->timeLeftMode = 1;
      window.setAlwaysOnTop(true);
      window.getSkin()->getState()->manualAdvance = 1;
      window.getSkin()->getState()->noMouseWheel = 1;
      window.getSkin()->getState()->recycleBin = 0;
      window.getSkin()->getState()->showNumbersInPlaylist = 0;
      window.getSkin()->getState()->zeroPadNumbers = 1;
      window.getSkin()->getState()->playlistFontSize = 16;
      window.getSkin()->getState()->playlistCustomFont = 1;
      wcscpy(window.getSkin()->getState()->playlistFontName, L"Courier New");
      window.getSkin()->getState()->playlistScrollSize = 3;
      window.getSkin()->getState()->playlistDirection = 2;
      window.getSkin()->getState()->playlistWheelDouble = 0;

      playback.setForceMono(true);
      playback.setThreadPriority(1);
      playback.setShuffleMorphRate(20);
      playback.setSortFilesByName(true);

      playback.setAdvancedTitleFormat(true);
      playback.setTitleFormat("%title% (%album%)");
      playback.setMetadataReading(1);
      playback.setConvertUnderscores(true);
      playback.setConvertPercent20(true);

      Config config;
      SaveSettings(config, &window, &playback, L"/tmp/the skin of the player");
      Check(config.save(), "the settings of the player are written into the file");

      /* the player comes back the way it was left */
      SkinWindow other;
      if (!other.create(wideSkin, wideSkin))
      {
        printf("FAIL: cannot make the window of the player again\n");
        return 1;
      }

      Playback otherPlayback;
      other.setPlayback(&otherPlayback);

      Config read;
      Check(read.open(), "the file of the settings is read");

      LoadSettings(read, &other, &otherPlayback);

      Check(other.getSkin()->getState()->volume == 77,
            "the volume of the player comes back");
      Check(other.getSkin()->getState()->balance == -33,
            "the balance of the player comes back");
      Check(other.getSkin()->getState()->shuffle == 1,
            "the switch of the shuffle of the player comes back");
      Check(other.getSkin()->getState()->repeat == 1,
            "the switch of the repeat of the player comes back");
      Check(otherPlayback.getEqualizer()->isEnabled(),
            "the equalizer of the player comes back switched on");
      Check(otherPlayback.getEqualizer()->getBand(0) == 50,
            "the bands of the equalizer of the player come back");

      Check(other.getSkin()->getState()->timeLeftMode == 1,
            "the time that is left comes back");
      Check(other.isAlwaysOnTop(),
            "the window of the player always in front comes back");
      Check(other.getSkin()->getState()->manualAdvance == 1,
            "the switch of the manual advance comes back");
      Check(other.getSkin()->getState()->noMouseWheel == 1,
            "the switch of the mouse wheel comes back");
      Check(other.getSkin()->getState()->recycleBin == 0,
            "the switch of the bin of the trash comes back");
      Check(other.getSkin()->getState()->showNumbersInPlaylist == 0,
            "the switch of the numbers of the list comes back");
      Check(other.getSkin()->getState()->zeroPadNumbers == 1,
            "the switch of the zeros of the numbers comes back");
      Check(other.getSkin()->getState()->playlistFontSize == 16,
            "the size of the font of the list comes back");
      Check(other.getSkin()->getState()->playlistCustomFont == 1,
            "the switch of the font of the list comes back");
      Check(wcscmp(other.getSkin()->getState()->playlistFontName, L"Courier New") == 0,
            "the font of the list comes back");
      Check(other.getSkin()->getState()->playlistScrollSize == 3,
            "the size of the scroll of the list comes back");
      Check(other.getSkin()->getState()->playlistDirection == 2,
            "the way the names of the songs are written comes back");
      Check(other.getSkin()->getState()->playlistWheelDouble == 0,
            "the switch of the wheel of the mouse comes back");

      Check(otherPlayback.isForceMono(),
            "the switch of the sound into one channel comes back");
      Check(otherPlayback.getThreadPriority() == 1,
            "the priority of the thread that plays the sound comes back");
      Check(otherPlayback.getShuffleMorphRate() == 20,
            "the rate of the shuffle of the songs comes back");
      Check(otherPlayback.isSortFilesByName(),
            "the switch of the order of the songs that are put in the list comes back");

      Check(otherPlayback.isAdvancedTitleFormat(),
            "the switch of the format of the names of the songs comes back");
      Check(otherPlayback.getTitleFormat() == "%title% (%album%)",
            "the format of the names of the songs comes back");
      Check(otherPlayback.getMetadataReading() == 1,
            "the way the names of the tags are read comes back");
      Check(otherPlayback.isConvertUnderscores(),
            "the switch of the lines of the names of the songs comes back");
      Check(otherPlayback.isConvertPercent20(),
            "the switch of the %20 of the names of the songs comes back");

      wchar_t text[1024];
      read.getString("Winamp", "skin", text, 1024, L"");
      Check(wcscmp(text, L"/tmp/the skin of the player") == 0,
            "the skin of the player comes back");
    }

    unlink("/tmp/winamp-settings-test.ini");

    printf("%s\n", g_failures ? "FAIL" : "OK");
    return g_failures ? 1 : 0;
  }
}
