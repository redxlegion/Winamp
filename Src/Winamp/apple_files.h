/*
  The files of macOS: the shortcuts of the finder and the directories
  with songs in them.

  A shortcut of the finder is a file that points at another file, and the
  song that is in it is the song of the file it points at.  A directory
  holds the songs of the files in it, the same way the client of windows
  puts the songs of a directory into the list of the songs when it is
  dropped on the window of it.
*/

#ifndef NULLSOFT_WINAMP_APPLE_FILES_H
#define NULLSOFT_WINAMP_APPLE_FILES_H

#include <wctype.h>

#include <string>
#include <vector>

#import <Foundation/Foundation.h>

#include "text.h"
#include "apple_text.h"

/*
  The kinds of the files of songs that the player knows.
*/
inline bool IsSongFile(const std::wstring &path)
{
  static const char *kinds[] = {
    "mp3", "m4a", "mp4", "aac", "wav", "wave", "aif", "aiff", "aifc",
    "alac", "caf", "flac", "ogg", "oga", NULL
  };

  size_t dot = path.find_last_of(L'.');
  if (dot == std::wstring::npos)
    return false;

  std::string kind;
  for (size_t at = dot + 1; at < path.size(); at++)
  {
    wchar_t letter = (wchar_t)towlower(path[at]);
    if (letter > 127)
      return false;

    kind += (char)letter;
  }

  for (size_t i = 0; kinds[i]; i++)
    if (kind == kinds[i])
      return true;

  return false;
}

/*
  The file that a shortcut of the finder points at.  A file that is not a
  shortcut is the file itself.
*/
inline std::wstring ResolveShortcut(const std::wstring &path)
{
  if (path.empty())
    return path;

  NSString *name = [NSString stringWithUTF8String:Utf8FromWide(path).c_str()];
  if (!name)
    return path;

  NSURL *url = [NSURL fileURLWithPath:name];
  if (!url)
    return path;

  /*
    The shortcut is the file that the system says is a shortcut of the
    finder.  A file that is not a shortcut is the file itself, and it is
    not turned into the way that the system writes it.
  */
  NSError *error = nil;
  id value = nil;
  if (![url getResourceValue:&value forKey:NSURLIsAliasFileKey error:&error] ||
      ![value boolValue])
    return path;

  NSURL *target = [NSURL URLByResolvingAliasFileAtURL:url options:0 error:&error];
  if (!target || !target.path)
    return path;

  std::wstring resolved = WideFromUtf8(Utf8FromNSString(target.path));
  if (resolved.empty())
    return path;

  return resolved;
}

/*
  The songs of the files: a shortcut holds the song of the file it points
  at, and a directory holds the songs of the files in it.
*/
inline std::vector<std::wstring> SongsOfFiles(const std::vector<std::wstring> &paths)
{
  std::vector<std::wstring> songs;

  for (size_t i = 0; i < paths.size(); i++)
  {
    if (paths[i].empty())
      continue;

    NSString *name = [NSString stringWithUTF8String:Utf8FromWide(paths[i]).c_str()];
    if (!name)
      continue;

    BOOL isDirectory = NO;
    if (![[NSFileManager defaultManager] fileExistsAtPath:name isDirectory:&isDirectory] ||
        !isDirectory)
    {
      /* a shortcut of the finder is the file that it points at */
      songs.push_back(ResolveShortcut(paths[i]));
      continue;
    }

    /* the songs of a directory are the files of it, in the order of their names */
    NSArray *files = [[[NSFileManager defaultManager] contentsOfDirectoryAtPath:name error:nil]
        sortedArrayUsingSelector:@selector(localizedStandardCompare:)];
    for (NSString *file in files)
    {
      std::wstring song = WideFromUtf8(Utf8FromNSString([name stringByAppendingPathComponent:file]));
      if (!song.empty() && IsSongFile(song))
        songs.push_back(song);
    }
  }

  return songs;
}

#endif
