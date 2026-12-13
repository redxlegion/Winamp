/*
  Checks the files that the player opens, the way the client of windows
  does them.

  The button of the files of the window of the player opens the files of
  the system, and the files that are chosen take the place of the songs
  of the list and they play.  The menu of the list of the songs adds the
  files to the songs of the list and leaves the songs that are in it
  alone.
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
#include <sys/stat.h>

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
  The window of the player, with the files that are chosen in it kept
  out of the panel of the system.
*/
class TestWindow : public SkinWindow
{
public:
  std::vector<std::wstring> files;
  std::vector<std::wstring> folders;

protected:
  bool askForFiles(std::vector<std::wstring> &names) override
  {
    names = files;
    return !names.empty();
  }

  bool askForFolder(std::vector<std::wstring> &names) override
  {
    names = folders;
    return !names.empty();
  }
};

static std::wstring Wide(const char *path)
{
  std::wstring name;
  for (const char *at = path; *at; at++)
    name += (wchar_t)(unsigned char)*at;
  return name;
}

int main(int argc, char **argv)
{
  /* the output is not held back, so that the place of a crash is known */
  setvbuf(stdout, NULL, _IONBF, 0);

  const char *skin = (argc > 1 ? argv[1] : ".");
  const char *plugins = (argc > 2 ? argv[2] : "plugins");
  const char *song = (argc > 3 ? argv[3] : "/tmp/winamp-files-test.wav");
  const char *folder = (argc > 4 ? argv[4] : "/tmp/winamp-files-test-folder");

  @autoreleasepool
  {
    if (!WriteWave(song, 3000, 44100))
    {
      printf("FAIL: cannot make the song of the test\n");
      return 1;
    }

    /* a folder with a song in it */
    mkdir(folder, 0755);
    char folderSong[1024];
    snprintf(folderSong, sizeof(folderSong), "%s/folder-song.wav", folder);
    if (!WriteWave(folderSong, 3000, 44100))
    {
      printf("FAIL: cannot make the song of the folder of the test\n");
      return 1;
    }

    NSApplication *app = [NSApplication sharedApplication];
    [app setActivationPolicy:NSApplicationActivationPolicyRegular];
    [app finishLaunching];

    std::wstring wideSkin = Wide(skin);
    std::wstring widePlugins = Wide(plugins);
    std::wstring wideSong = Wide(song);
    std::wstring wideFolder = Wide(folder);

    TestWindow window;
    if (!window.create(wideSkin.c_str(), wideSkin.c_str()))
    {
      printf("FAIL: cannot make the window of the player\n");
      return 1;
    }

    Playback playback;
    playback.setPluginDirectory(widePlugins.c_str());
    window.setPlayback(&playback);

    /* a song that is in the list of the songs already */
    const wchar_t *first = wideSong.c_str();
    playback.addFiles(&first, 1);

    Check(playback.getFileCount() == 1, "the list of the songs has the song of the test");

    /*
      The button of the files of the window of the player: the files that
      are chosen take the place of the songs of the list and they play.
    */
    window.files.push_back(wideSong);

    window.openFiles();

    Check(playback.getFileCount() == 1,
          "the files take the place of the songs of the list");
    Check(playback.isPlaying(), "the song that was chosen plays");

    usleep(500000);
    Check(playback.getTime() > 0, "the time of the song goes on");

    /*
      The menu of the list of the songs: the files are added to the songs
      of the list and the songs that are in it stay.
    */
    playback.stop();

    window.files.clear();
    window.files.push_back(wideSong);

    window.addFilesToPlaylist();

    Check(playback.getFileCount() == 2,
          "the files are added to the songs of the list");
    Check(!playback.isPlaying(),
          "nothing plays when the files are added to the list");

    /*
      The folder of the files: the songs of the folder take the place of
      the songs of the list and nothing plays.
    */
    playback.stop();

    window.folders.clear();
    window.folders.push_back(wideFolder);

    window.openFolder();

    Check(playback.getFileCount() == 1,
          "the songs of the folder take the place of the songs of the list");
    Check(!playback.isPlaying(),
          "nothing plays when the songs of the folder are opened");

    /*
      The folder of the list of the songs: the songs of the folder are
      added to the songs of the list.
    */
    window.openFolder();
    window.folders.clear();
    window.folders.push_back(wideFolder);

    window.addFolderToPlaylist();

    Check(playback.getFileCount() == 2,
          "the songs of the folder are added to the songs of the list");

    printf("%s\n", g_failures ? "FAIL" : "OK");
    return g_failures ? 1 : 0;
  }
}
