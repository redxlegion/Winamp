/*
  Checks the files of macOS.

  A shortcut of the finder is a file that points at another file, and the
  song that is in it is the song of the file it points at.  A directory
  holds the songs of the files in it, the same way the client of windows
  puts the songs of a directory into the list of the songs when it is
  dropped on the window of it.

  The test makes a directory with a song in it, and looks at the songs
  that the files of it hold.
*/

#define ThreadID CarbonThreadID
#import <AppKit/AppKit.h>
#undef ThreadID

#undef MAX
#undef MIN
#undef ABS

#include <stdio.h>
#include <string.h>
#include <wchar.h>

#include "../Src/Winamp/apple_files.h"
#include "../Src/Winamp/text.h"
#include "session_locked.h"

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

/* the directory of the test is made empty */
static bool PrepareDirectory(const std::string &path)
{
  NSString *dir = [NSString stringWithUTF8String:path.c_str()];
  if (!dir)
    return false;

  NSFileManager *files = [NSFileManager defaultManager];
  NSError *error = nil;
  [files removeItemAtPath:dir error:nil];
  return [files createDirectoryAtPath:dir
           withIntermediateDirectories:YES
                          attributes:nil
                               error:&error];
}

/* the directory of the test is let go */
static void CleanUpDirectory(const std::string &path)
{
  NSString *dir = [NSString stringWithUTF8String:path.c_str()];
  if (!dir)
    return;

  NSError *error = nil;
  [[NSFileManager defaultManager] removeItemAtPath:dir error:&error];
}

/* the shortcut of the finder is made with the finder, for there is no
   other way of making one */
static bool MakeAlias(const std::string &alias, const std::string &target, bool *timedOut)
{
  if (timedOut)
    *timedOut = false;

  NSString *shortcut = [NSString stringWithUTF8String:alias.c_str()];
  NSString *targetName = [NSString stringWithUTF8String:target.c_str()];
  if (!shortcut || !targetName)
    return false;

  NSString *directory = [shortcut stringByDeletingLastPathComponent];
  NSString *name = [shortcut lastPathComponent];

  NSString *script = [NSString stringWithFormat:
      @R"(tell application "Finder" to make new alias file at POSIX file "%@/" to POSIX file "%@" with properties {name:"%@"})",
      directory, targetName, name];

  NSTask *task = [[NSTask alloc] init];
  [task setLaunchPath:@"/usr/bin/osascript"];
  [task setArguments:@[@"-e", script]];
  /* the Finder says what it did, and the test does not want to hear it */
  [task setStandardOutput:[NSPipe pipe]];

  NSError *error = nil;
  if (![task launchAndReturnError:&error])
    return false;

  /*
    The finder does not answer when the session of the system is locked,
    so the task is given a while and then it is stopped, for the test
    waits for nothing that will not come.
  */
  NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:10];
  while ([task isRunning] && [deadline timeIntervalSinceNow] > 0)
    CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.05, false);

  if ([task isRunning])
  {
    [task terminate];
    [task waitUntilExit];

    if (timedOut)
      *timedOut = true;

    return false;
  }

  return [task terminationStatus] == 0;
}

/* makes a file with a sound in it, so that there is a song to play */
static bool WriteWave(const char *path)
{
  FILE *file = fopen(path, "wb");
  if (!file)
    return false;

  static const unsigned char header[44] = {
    'R', 'I', 'F', 'F', 0x24, 0x08, 0, 0, 'W', 'A', 'V', 'E', 'f', 'm', 't', ' ',
    16, 0, 0, 0, 1, 0, 2, 0, 0x44, 0xAC, 0, 0, 0x88, 0x58, 1, 0, 2, 0, 16, 0,
    'd', 'a', 't', 'a', 0, 0, 0, 0
  };

  fwrite(header, 1, sizeof(header), file);
  fclose(file);
  return true;
}

int main(int argc, char **argv)
{
  @autoreleasepool
  {
    const char *directory = (argc > 1 ? argv[1] : "/tmp/winamp-files-test");

    /* the directory of the test is made empty */
    if (!PrepareDirectory(directory))
    {
      printf("FAIL: cannot make the directory of the test\n");
      return 1;
    }

    std::string song = std::string(directory) + "/The Song.mp3";
    if (!WriteWave(song.c_str()))
    {
      printf("FAIL: cannot make the song of the test\n");
      return 1;
    }

    /* a file that is not a song is not a song */
    std::string text = std::string(directory) + "/notes.txt";
    WriteWave(text.c_str());

    Check(IsSongFile(WideFromUtf8(song)), "the song of the test is a song of the player");
    Check(!IsSongFile(WideFromUtf8(text)), "the file of the notes is not a song of the player");
    Check(!IsSongFile(WideFromUtf8(directory)), "the directory of the test is not a song of the player");

    /* the songs of the directory are the files of it */
    std::vector<std::wstring> paths;
    paths.push_back(WideFromUtf8(directory));

    std::vector<std::wstring> songs = SongsOfFiles(paths);
    Check(songs.size() == 1, "the directory of the test holds one song");
    if (songs.size() == 1)
      Check(songs[0] == WideFromUtf8(song), "the song of the directory is the file of it");

    /* a file that is not a directory is the song of it */
    std::vector<std::wstring> one;
    one.push_back(WideFromUtf8(song));

    songs = SongsOfFiles(one);
    Check(songs.size() == 1, "the song of the test is one song");
    if (songs.size() == 1)
      Check(songs[0] == WideFromUtf8(song), "the song of the test is the file of it");

    /* a shortcut of the finder is the file that it points at */
    std::string shortcut = std::string(directory) + "/Downloads - Shortcut";
    if (SessionIsLocked())
      printf("the session of the system is locked, so the shortcut of the finder is not looked at\n");
    else
    {
      bool timedOut = false;
      if (MakeAlias(shortcut, song, &timedOut))
      {
        std::vector<std::wstring> alias;
        alias.push_back(WideFromUtf8(shortcut));

        songs = SongsOfFiles(alias);
        Check(songs.size() == 1, "the shortcut of the finder is one song");
        if (songs.size() == 1)
        {
          /* the way of the file of the shortcut is the one that the system
             gives, and it is not the one that was written */
          std::wstring name = songs[0].substr(songs[0].find_last_of(L'/') + 1);
          Check(name == L"The Song.mp3",
                "the song of the shortcut is the file that it points at");
        }
      }
      else if (timedOut)
      {
        printf("FAIL: the finder does not answer, so the shortcut of it cannot be made\n");
        g_failures++;
      }
      else
      {
        printf("FAIL: the shortcut of the finder cannot be made\n");
        g_failures++;
      }
    }

    CleanUpDirectory(directory);

    printf("%s\n", g_failures ? "FAIL" : "OK");

    return g_failures ? 1 : 0;
  }
}
